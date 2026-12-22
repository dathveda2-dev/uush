# `uush` — UU-Shell Original Design Specification (v0.6.0 Status)

> *"Like UU-Matter from IC2: universal, shapeless data that materializes into any object on your system."*

> **Status (`v0.6.0`):** This document preserves the original design specification for `uush`. For the **current implemented architecture**, see [`docs/ARCHITECTURE.md`](./docs/ARCHITECTURE.md). For the **live auto-generated reference of all 204 cmdlets across 17 modules**, see [`docs/CMDLETS.md`](./docs/CMDLETS.md). For prompt/hook/terminal customization, see [`docs/RICING.md`](./docs/RICING.md). For an objective comparison with Bash/Zsh, Nushell, and PowerShell, see [`docs/COMPARISON.md`](./docs/COMPARISON.md).

`uush` (4 characters, pronounced *oo-shell*) is a Linux-native, **object-based, self-describing shell** written in **Zig**. Instead of raw byte streams or heavyweight managed runtimes, `uush` adopts a discoverable **reflection & object-pipeline model** (`Verb-Noun` cmdlets, `-Param` flags, `$_` filter blocks, `Get-Command`, `Get-Member`, `Get-Help`) built directly on Linux kernel/userspace interfaces—while staying fast, tiny, and interoperable with standard POSIX binaries. It is a **Linux-native object shell**, not a Windows `.ps1` emulator.

---

## 1. Design Goals & Non-Goals

### Goals
- **4-character identity & ergonomics:** Fast single static binary (`uush`), low startup latency (< 10 ms to prompt).
- **True object reflection:** Every built-in cmdlet, parameter, return type, property, and method is registered in a runtime **Reflection Registry**. `Get-Command`, `Get-Member`, `Get-Help`, and smart tab-completion are derived automatically from that single source of truth.
- **Direct OS truth (no text scraping):** Core providers talk to Linux directly via syscalls, `/proc`, `/sys`, **Netlink**, `udev`, and **D-Bus introspection XML** instead of parsing `ps`/`ls`/`ip` stdout.
- **Deterministic pipelines:** Typed schemas, explicit error unions (non-zero exit codes / structured error records, never silent swallowed failures), and predictable pipeline streaming.
- **Zero-friction POSIX fallback:** Legacy CLI tools (`git`, `rg`, `ffmpeg`, `nvim`) work seamlessly via normal TTY/pipe forwarding when no typed adapter exists.

### Non-Goals (for MVP)
- 100% POSIX/Bash script compatibility (users can invoke `sh -c` or `#!/bin/sh` when needed).
- Wrapping every Linux binary in existence on day one—focus on core OS subsystems + extensible modules.
- Heavy VM/GC runtime (no .NET, JVM, or Python embedding in the core binary).

---

## 2. High-Level Architecture

```mermaid
flowchart TD
    Input["User Input / Script"] --> LineEdit["Line Editor & Smart Completion"]
    LineEdit --> Parser["Lexer / Parser (AST)"]
    Parser --> Resolver["Command Resolver"]

    subgraph Registry["Reflection Registry (Source of Truth)"]
        Comptime["Comptime Core Cmdlets"]
        DBusRefl["D-Bus XML Auto-Reflector"]
        Modules["Provider Modules (pkg, init, etc.)"]
        Specs["External CLI Flag Specs"]
    end

    Resolver --> Registry
    Resolver --> Exec["Pipeline Execution Engine"]

    subgraph Providers["Direct Linux OS Providers"]
        FS["Syscalls (statx / getdents64)"]
        Proc["/proc & /sys / udev"]
        Net["Netlink (links, routes, sockets)"]
        DBus["D-Bus (systemd, NM, BlueZ, PipeWire)"]
    end

    Exec -->|"In-Process Typed Stream"| Providers
    Exec -->|"JSON Adapter / Raw Pipe"| POSIX["External POSIX Binaries"]
    Exec --> Renderer["TTY Renderer (Table / List / JSON / Raw)"]
```

### Memory & Performance Model (`zig-unchained` / Zig 0.17.1)
- **Toolchain & release flags:** Built with **Zig `0.17.1`** using `ReleaseFast`, `.cpu_model = .native`, `exe.lto = .full`, `.single_threaded = true`, `.strip = true`, and `.omit_frame_pointer = true`.
- **Single-threaded core** for built-in cmdlet pipelines (no spawning subshells per pipe stage, no lock overhead).
- **Per-command `ArenaAllocator` (`reset(.retain_capacity)`):** Short-lived object allocations created during a pipeline stage are reset in bulk when the stage drains or the prompt returns, reusing warm pages with zero allocator churn.
- **Direct syscalls & SIMD:** Bare-metal Linux syscalls (`std.os.linux`, `/proc`, `/sys`, Netlink, D-Bus) plus `@Vector` / AVX2 scanning where hot (lexing, filtering, string matching, table width calculation).
- **Lazy iterator pipelines:** Commands pull/push one `Value` (or small batch) at a time so `Get-ChildItem / -Recurse | Where-Object ... | Select-Object -First 10` stops immediately without buffering the whole filesystem.

---

## 3. Object & Reflection Model

Every value flowing through a `uush` pipeline is a typed, inspectable `Value` backed by a `TypeInfo` descriptor.

```zig
pub const TypeId = u32;

pub const PropertyInfo = struct {
    name: []const u8,
    type_id: TypeId,
    doc: []const u8,
    read_only: bool = true,
};

pub const MethodInfo = struct {
    name: []const u8,
    params: []const ParamInfo,
    return_type: TypeId,
    doc: []const u8,
    invoke: *const fn (ctx: *ExecCtx, self: Value, args: []const Value) anyerror!Value,
};

pub const TypeInfo = struct {
    id: TypeId,
    name: []const u8,          // e.g. "Linux.Process", "Linux.NetAdapter"
    summary: []const u8,
    default_props: []const []const u8, // Columns shown in default table view
    properties: []const PropertyInfo,
    methods: []const MethodInfo,
};

pub const Value = union(enum) {
    null_val,
    bool_val: bool,
    int_val: i64,
    uint_val: u64,
    float_val: f64,
    string: []const u8,
    bytes: []const u8,
    list: []const Value,
    object: ObjectRef,         // Ptr/handle + TypeId -> fields + live methods
    err: ErrorRecord,
};
```

### `ObjectRef` & Live Methods
Unlike pure JSON shells, an `ObjectRef` carries its `TypeId`, so it can expose **live actions**:
- `$proc = Get-Process -Name firefox`
- `$proc | Get-Member` → lists properties (`Pid`, `Name`, `MemoryBytes`, `CpuNs`, `State`, `CmdLine`) **and** methods (`Kill()`, `Signal(sig)`, `OpenFiles()`).
- `$svc = Get-Service -Name NetworkManager`
- `$svc.Restart()` (or `Restart-Service -Name NetworkManager`)

---

## 4. `Verb-Noun` Cmdlet Contract

Core cmdlets use Zig `comptime` metadata to register themselves into the `Reflection Registry` with zero boilerplate duplication:

```zig
pub const Verb = enum {
    Get, Set, New, Remove,
    Start, Stop, Restart, Reload,
    Find, Select, Where, Sort, Group, Measure, Format,
    Invoke, Open, Export, Import,
};

pub const ParamInfo = struct {
    name: []const u8,          // e.g. "Name", "Pid", "Recurse"
    short: ?u8 = null,         // e.g. 'n'
    type_id: TypeId,
    required: bool = false,
    positional: ?u8 = null,
    from_pipeline: bool = false,
    doc: []const u8,
};

pub const CmdletInfo = struct {
    verb: Verb,
    noun: []const u8,          // Full name: "Get-Process"
    aliases: []const []const u8, // e.g. "ps", "gps"
    summary: []const u8,
    params: []const ParamInfo,
    output_type: TypeId,
    run: *const fn (ctx: *ExecCtx, args: BoundArgs, in: ?*ValueStream) anyerror!ValueStream,
};
```

### Case Sensitivity & Aliases
- Cmdlet names and parameter names are **case-insensitive** in lookup (`get-process -name ssh` == `Get-Process -Name ssh`), while canonical display uses `PascalCase` (`Verb-Noun`).
- Built-in short aliases keep daily typing fast (`ps` → `Get-Process`, `ls` → `Get-ChildItem`, `gm` → `Get-Member`, `gcm` → `Get-Command`, `where` / `?` → `Where-Object`, `select` → `Select-Object`, `sort` → `Sort-Object`).

---

## 5. Core Self-Discovery Commands (MVP Set)

| Cmdlet | Alias | Purpose |
|---|---|---|
| `Get-Command [-Name] [-Verb] [-Noun]` | `gcm` | Lists all cmdlets, aliases, D-Bus methods, and known external CLIs with parameter metadata. |
| `Get-Member [-InputObject]` | `gm` | Prints `TypeInfo`, properties, types, and methods of objects in the pipeline. |
| `Get-Help <Name> [-Full]` | `help` | Renders structured docs, parameter sets, types, and examples from `CmdletInfo`. |
| `Where-Object <Filter>` | `where`, `?` | Filters typed object streams lazily. |
| `Select-Object [-Property] [-First] [-Last]` | `select` | Projects specific columns or slices streams. |
| `Sort-Object [-Property] [-Descending]` | `sort` | Sorts objects by a typed property (numbers sort numerically, not lexically). |
| `Format-Table` / `Format-List` / `ConvertTo-Json` | `ft`, `fl` | Explicit output formatters. |

### Example Session
```powershell
uush> Get-Command -Verb Get
uush> Get-Process | Where-Object { $_.MemoryBytes -gt 500MB } | Sort-Object -Property CpuNs -Descending | Select-Object -First 5 Name, Pid, MemoryBytes
uush> Get-Service -Name sshd | Get-Member
uush> Get-NetAdapter | Where-Object { $_.State -eq "Up" }
```

---

## 6. Direct Linux OS Providers

### Phase 1: Built-in Core (Zero External Dependencies)
- **Filesystem (`fs`)**: `statx`, `getdents64`, `readlink`, `xattr` → `Get-ChildItem`, `Get-Item`, `New-Item`, `Remove-Item`, `Copy-Item`, `Move-Item`.
- **Processes (`proc`)**: `/proc/<pid>/{stat,status,cmdline,environ,fd,maps}` → `Get-Process`, `Stop-Process`, `Get-SystemInfo`.
- **Users/Env (`sys`)**: `passwd`/`group` + env vars → `Get-User`, `Get-Env`, `Set-Env`.

### Phase 2: Kernel & System Introspection
- **Networking (`netlink`)**: Direct `AF_NETLINK` (`NETLINK_ROUTE`, `NETLINK_SOCK_DIAG`) → `Get-NetAdapter`, `Get-NetRoute`, `Get-NetConnection` (no scraping `ip`/`ss`).
- **Devices (`sysfs` / `udev`)**: `/sys/class`, `/sys/block`, `uevent` → `Get-Device`, `Get-Disk`, `Get-Mount`.

### Phase 3: D-Bus Auto-Reflection *(Deferred / Post-v0.6.0)*
- Connect directly to the system and session D-Bus sockets.
- Parse standard `org.freedesktop.DBus.Introspectable.Introspect` XML.
- Dynamically register types, properties, and methods for **systemd**, **NetworkManager**, **UDisks2**, **BlueZ**, **PipeWire/WirePlumber**, and XDG Portals.
- Powers `Get-Service`, `Start-Service`, `Stop-Service`, `Restart-Service`, `Get-DbusObject`, and `Invoke-DbusMethod` without hardcoding every daemon.

### Phase 4: Distro Provider Modules
Pluggable modules for distro-specific tooling:
- Package managers: `portage` (`emerge`), `apt`, `pacman`, `dnf` → unified `Get-Package`, `Install-Package`, `Update-Package`.
- Init systems: `systemd` (via D-Bus), `openrc`, `runit` → unified `Get-Service` contract.
- Containers: Docker / Podman Unix sockets (native JSON HTTP API) → `Get-Container`, `Stop-Container`.

---

## 7. External POSIX Interop

When the parser encounters a command not in the Reflection Registry:
1. **Typed Adapter check:** If a registered adapter exists (e.g., wrapping `lsblk -J`, `ip -j`, `journalctl -o json`), invoke it and parse into a typed `ValueStream`.
2. **CLI Spec check:** If a flag spec exists (for `Get-Command` / completion), expose its flags and descriptions in tab-completion and `Get-Help`.
3. **Raw POSIX passthrough:** Spawn via `fork`/`exec` (or `posix_spawn`), wiring TTY/stdin/stdout/stderr directly with proper signal handling and job control.
4. **Object-to-byte boundary:** If a typed stream is piped *into* an external POSIX binary (`Get-Process | grep ssh`), serialize objects using default formatter (or compact JSON with `--json` / explicit `ConvertTo-Json`) to the child's `stdin`.

---

## 8. Building Off an Existing Zig Shell

If you fork or build on top of an existing Zig shell, evaluate these boundaries cleanly:

| Reuse as-is | Replace / Extend |
|---|---|
| Raw terminal mode, line editing, keybindings | Pipeline execution engine (raw fd pipes → dual typed stream + fd pipe) |
| Command history persistence & prompt rendering | AST nodes (add `Verb-Noun`, `-Param`, `{ filter }` script blocks, `$var.Prop` / `$var.Method()`) |
| Signal handling (`SIGINT`, `SIGTSTP`, `SIGCHLD`) & job control | Tab-completion source (wire directly into `Reflection Registry`) |
| Subprocess spawning & PATH resolution | Built-ins (replace ad-hoc builtins with `comptime` `CmdletInfo` registry) |

---

## 9. Visual Identity (Optional IC2 Nod)

- **Name:** `uush` (*UU-Shell*)
- **Default accent palette:** Deep UU-Matter violet (`#8B5CF6`) and magenta (`#C026D3`) for table headers, type badges, and prompt glyph, with clean monochrome fallback when `NO_COLOR` is set or stdout is not a TTY.

---

## 10. MVP Roadmap & Implemented Status

### Implemented Status (`v0.6.0`)
- **Shipped:** Core shell & line editor (`src/ux.zig`), control flow (`&&`, `||`, `;`, `$(...)`, `>`/`>>`), unified Reflection Registry (**204 cmdlets**, **17 modules**, **258 aliases**, **107 `TypeInfo` schemas**), `O(depth)` streaming `Get-ChildItem -Recurse`, direct Linux providers (`/proc`, `/sys`, `statfs(2)`, `AF_NETLINK`, OpenRC/systemd, Portage/dpkg/pacman/Flatpak, ELF, BLAKE3), and full ricing support (Starship, Oh-My-Posh, zoxide, OSC 7/133). See [`docs/ARCHITECTURE.md`](./docs/ARCHITECTURE.md) and [`docs/CMDLETS.md`](./docs/CMDLETS.md).
- **Deferred / Future ideas:** Dynamic D-Bus XML auto-reflection, container Unix socket streaming, and loadable external module ABIs remain post-`v0.6.0` exploration items.

### MVP Roadmap (Historical)
1. **Milestone 0 — Foundation:** Evaluate/fork target Zig shell base (or minimal REPL), verify build/test loop, add `ArenaAllocator` per command. *(Done)*
2. **Milestone 1 — Reflection Core:** Implement `TypeInfo`, `Value`, `ObjectRef`, `CmdletInfo`, and the `Reflection Registry`. Ship `Get-Command`, `Get-Member`, `Get-Help`, `Select-Object`, `Where-Object`, `Sort-Object`, and `Format-Table`. *(Done)*
3. **Milestone 2 — Native OS Providers:** Ship `Get-Item`, `Get-ChildItem`, `Get-Process`, `Stop-Process`, `Get-Env` using direct syscalls and `/proc`. Add smart tab-completion from the registry. *(Done)*
4. **Milestone 3 — System Introspection:** Add Netlink networking cmdlets (`Get-NetAdapter`, `Get-NetConnection`) and system/service introspection (`Get-Service`, `Restart-Service`, kernel/hardware/dev providers). *(Done; D-Bus XML auto-reflector deferred)*
5. **Milestone 4 — Module Ecosystem:** Organize providers into 17 built-in modules with automated collision/type-coverage audits and add ricing/shell integration (`Uush.Ricing`). *(Done; dynamic ABI loading deferred)*

---

## 11. Locked Design Decisions

1. **Base shell:** Built from scratch in pure Zig (clean typed object pipeline + `Reflection Registry` from line 1, no byte-stream shell fork to fight).
2. **Expression/script syntax:** **Object-pipeline ergonomics** — `Verb-Noun`, `-Param`, `{ ... }` script blocks, `$_` pipeline variable, `-eq`/`-ne`/`-gt`/`-ge`/`-lt`/`-le`/`-like`/`-match`/`-and`/`-or`/`-not` operators, byte-size literals (`500MB`, `4KB`), and `$var.Prop` access, paired with familiar Linux shell control flow (`&&`, `||`, `;`, `$(...)`, `>`/`>>`).
3. **Type strictness (default proposal):** Strict parameter binding at runtime using `CmdletInfo` schemas with explicit unit/literal coercions (`500MB`, `"42"` → `int`), for deterministic errors.
4. **Module loading (default proposal):** Compile-time Zig modules for MVP (zero overhead, single static binary); optional dynamic ABI later once the core settles.
