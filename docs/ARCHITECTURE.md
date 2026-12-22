# `uush` Architecture (`v0.6.0`)

`uush` is a deterministic, self-describing, Linux-native object shell written in pure **Zig 0.17.1** (`zig-unchained`). Across **26 Zig source files** (**31,252 LOC**), it compiles to a single **2.7 MB** static binary with **~1.1 ms** cold start (zero VM, zero GC, zero external runtime dependencies).

See also: [Cmdlet Reference (`CMDLETS.md`)](./CMDLETS.md) · [Ricing Guide (`RICING.md`)](./RICING.md) · [Comparison (`COMPARISON.md`)](./COMPARISON.md) · [Original Design Spec (`../SPEC.md`)](../SPEC.md)

---

## Execution Pipeline

```mermaid
flowchart TD
    Input["User Input / Script / ~/.uushrc"] --> UX["Line Editor & Completion<br/>(src/ux.zig)"]
    UX --> Control["Control Flow & Substitution<br/>(&&, ||, ;, $(...), > / >>)<br/>(src/control.zig)"]
    Control --> Parser["Tokenizer / Parser<br/>(Verb-Noun, -Param, { block })<br/>(src/parser.zig)"]
    Parser --> Shell["Shell Executor & Pipeline Engine<br/>(src/shell.zig)"]

    subgraph Registry["Reflection Registry (src/cmdlets.zig + src/types.zig)"]
        Cmds["204 Comptime Cmdlets<br/>17 Modules · 258 Aliases"]
        Types["107 TypeInfo Schemas<br/>(Value / Object / PropertyInfo)"]
    end

    Shell -->|"Lookup, Aliases, Fuzzy Suggest"| Registry
    Shell -->|"In-Process Typed Value Stream"| Providers["16 Direct Linux Provider Modules<br/>(/proc, /sys, statfs(2), AF_NETLINK,<br/>OpenRC/systemd, Portage/dpkg/pacman/Flatpak)"]
    Shell -->|"Expression Evaluation ($_)"| Expr["Filter Evaluator (src/expr.zig)"]
    Shell -->|"Smart Fallback / !cmd / Pipe"| POSIX["External POSIX Binaries<br/>(raw TTY or object-to-text boundary)"]
    Providers --> Format["Terminal-Aware Formatter<br/>(TIOCGWINSZ, Table/List/JSON/Raw)<br/>(src/format.zig)"]
    Shell --> Format
    Format --> TTY["Terminal / Pipe / Redirect<br/>(OSC 7 & OSC 133 via src/ricing.zig)"]
```

---

## Reflection Registry & Type System

Every value flowing through a `uush` pipeline is a strongly tagged `types.Value` union (`src/types.zig`):

```zig
pub const Value = union(enum) {
    null_val,
    bool_val: bool,
    int_val: i64,
    uint_val: u64,
    float_val: f64,
    string: []const u8,
    object: Object, // { type_info: *const TypeInfo, fields: []const Field }
};
```

Structured values carry a pointer to a compile-time `TypeInfo` descriptor (`src/types.zig`):

- **`TypeInfo`**: `id` (`TypeId` enum), canonical `name` (e.g., `"Linux.Process"`, `"Linux.FileItem"`), `summary`, `default_props` (columns shown in default table view), `properties` (`[]const PropertyInfo`), and `methods` (`[]const MethodInfo`).
- **`PropertyInfo`**: `name`, `type_name`, `doc`, and `read_only`.
- **`CmdletInfo`**: `verb` (`Verb` enum), `noun`, canonical `full_name` (`Verb-Noun`), `aliases`, `summary`, `params` (`[]const ParamInfo`), `output_type` (`TypeId`), and a canonical `example`.

### Comptime Registration & Automated Audit

All **204 cmdlets** across **17 modules** (`all_cmdlet_lists` / `module_names`) and **107 `TypeInfo` schemas** (`all_type_infos`) are registered statically in `src/cmdlets.zig`. `Get-Module`, `Get-Command`, `Get-Member`, `Get-Help`, `$_.` tab-completion, `-Param` completion, and `scripts/gen-docs.py` all read from this single source of truth.

`zig build test` executes an automated registry audit (`src/cmdlets.zig`) that guarantees:

- Exact registered cmdlet count matches the suite invariant (204).
- Zero case-insensitive collisions across all canonical cmdlet names.
- Zero case-insensitive collisions across all 258 built-in aliases.
- Every structured `output_type` has a corresponding `TypeInfo` entry in `all_type_infos` so `Get-Member` and `$_.` completion never drift.

---

## Streaming Engine (`streamGetChildItem`)

Filesystem recursion (`Get-ChildItem -Recurse`) streams entries incrementally via `providers_fs.streamGetChildItem()` instead of buffering an entire directory tree in memory:

- **`O(depth)` memory usage:** `walkDirStream()` maintains only a stack-scoped directory traversal, an inode `visited` set (preventing symlink/hardlink loops), and a scratch `item_arena` recycled between entries.
- **Virtual filesystem skipping:** When `opts.recurse` is active and `depth > 0`, Linux pseudo-filesystems (`/proc`, `/sys`, `/dev`, `/run`) are skipped automatically (`isVirtualFsPath()`), preventing stalls on infinite virtual trees while still allowing an explicit top-level `Get-ChildItem -Recurse /proc`.
- **Early termination (`Select-Object -First N`):** The emitter callback returns `bool`. Once a downstream limiter collects `N` items, it returns `false`, unwinding the walk immediately and closing all open directory handles.
- **`SIGINT` cancellation:** `src/shell.zig` installs a `handleSigInt` handler flipping an atomic `g_interrupted` flag. The streaming emitter checks `g_interrupted.load(.acquire)` on every object, cancelling active walks and returning cleanly to the interactive prompt without killing the shell.

---

## Memory & Performance (`zig-unchained`)

`build.zig` compiles release binaries with aggressive size and latency optimizations:

| Setting | Value | Effect |
| --- | --- | --- |
| Toolchain | Zig `0.17.1` | Latest language/stdlib features and `std.Io` |
| Optimization | `ReleaseFast` | Maximum runtime throughput |
| Link-Time Optimization | `exe.lto = .full` | Cross-module inlining and dead-code elimination |
| Threading | `.single_threaded = true` | Zero locking or thread-runtime overhead in pipelines |
| Symbols | `.strip = true` | Compact **2.7 MB** binary |
| Frame pointers | `.omit_frame_pointer = true` | Tighter codegen in hot loops |

At runtime, `Shell` holds a reusable `std.heap.ArenaAllocator` (`self.arena`) for per-command allocations and per-item scratch arenas during streaming walks, avoiding allocator churn across pipeline stages. Measured non-interactive cold start (`uush -c ''`, 10 runs on Linux) is **~1.1 ms median** (`1.00–1.43 ms`), well below the typical shell-prompt latency budget (1.8 ms or lower even under load).

---

## Source Module Map

All **26 Zig files** under `src/` (**31,252 LOC**):

| File | LOC | Responsibility |
| --- | ---: | --- |
| `src/main.zig` | 158 | Process entrypoint, CLI flag parsing (`-c`, `-q`, `--no-rc`, `-l`, `-v`, `-h`), interactive loop |
| `src/root.zig` | 50 | Public library exports and root `test` aggregation across all modules |
| `src/types.zig` | 380 | Core `Value`, `Object`, `TypeId`, `TypeInfo`, `PropertyInfo`, `MethodInfo`, `Verb`, `CmdletInfo` definitions |
| `src/parser.zig` | 163 | Argument lexer/parser for `Verb-Noun`, `-Param` flags, quoted strings, and `{ ... }` script blocks |
| `src/expr.zig` | 309 | Expression evaluator for `$_`, property access, byte-size literals, comparison & boolean operators |
| `src/control.zig` | 787 | Shell control flow (`&&`, `||`, `;`), nested `$(...)` command substitution (max depth 8), redirection (`>`, `>>`) |
| `src/shell.zig` | 1,222 | `Shell` state, RC loading, `source`, `ChPwd`/`PreCmd`/`PreExec` hook dispatch, pipeline executor, streaming `SIGINT` handling |
| `src/cmdlets.zig` | 1,141 | Unified Reflection Registry (`all_cmdlet_lists`, `module_names`, `all_type_infos`), `Uush.Core` cmdlets, collision/coverage audit tests |
| `src/format.zig` | 663 | Terminal-aware formatter (`TIOCGWINSZ`, `…` truncation, right-aligned numbers, table/list/JSON/raw output, ANSI palette) |
| `src/ux.zig` | 2,157 | Raw-mode line editor, history (`Ctrl+R`), multi-line prompt splitting, context-aware tab completion |
| `src/ricing.zig` | 1,389 | `Uush.Ricing`: Starship & Oh-My-Posh integration, custom prompts, OSC 7/133, `AliasStore`, `HookStore`, Levenshtein typo suggestions |
| `src/lang.zig` | 1,993 | `Uush.Language`: `VarStore`, `Where`/`ForEach`/`Measure`/`Group`/`Tee`, `ConvertFrom-Json` |
| `src/providers_sys.zig` | 1,290 | `Uush.System`: networking (`Get-NetAdapter`, `Get-NetConnection`), disks, `statfs(2)` mounts, services, `Stop-Process` |
| `src/providers_fs.zig` | 1,888 | `Uush.Filesystem`: `streamGetChildItem` O(depth) walker, file CRUD, content I/O, `Select-String`, virtual FS skipping |
| `src/providers_util.zig` | 1,729 | `Uush.Utility`: date/time, uptime, hashing, CSV/HTML converters, `Compare-Object`, `Out-*`, `Write-Host`, `New-Guid` |
| `src/providers_path.zig` | 1,214 | `Uush.Path`: path helpers, `LocationStack` (`Push`/`Pop-Location`), permissions, symlinks, archives, history |
| `src/providers_admin.zig` | 2,021 | `Uush.Admin`: users/groups, `AF_NETLINK` routes/IPs, DNS, HTTP requests, package managers (Portage/dpkg/pacman/Flatpak), service control |
| `src/providers_extra.zig` | 1,405 | `Uush.Hardware`: host/timezone, process spawn/wait, hex/Base64, JSON validation, clipboard, battery, thermal, PCI, USB |
| `src/providers_hw.zig` | 1,221 | `Uush.LinuxHw`: DMI hardware info, kernel counters, locale, kernel modules, `sysctl`, CPU/memory/GPU/display inspection |
| `src/providers_pscore.zig` | 853 | `Uush.Shell`: shell metadata (`Get-Verb`, `Get-Version`), diagnostic streams, `Read-Host`, `Format-Wide`/`Format-Custom`, `Get-Error` |
| `src/providers_net_text.zig` | 1,710 | `Uush.NetText`: ping, neighbor table, adapter stats, DNS servers, `/etc/hosts`, XML/YAML/StringData, string split/join, ACLs, open files, cron |
| `src/providers_desktop.zig` | 1,459 | `Uush.Desktop`: Flatpak, containers, audio devices, Git status/log/branch, listening ports, login sessions, fonts, benchmark |
| `src/providers_text.zig` | 1,305 | `Uush.Text`: `Skip`/`Reverse`/`Count`, number formatting, case/edit/trim/measure, URL/hex encoding, hashing, password generation |
| `src/providers_sys2.zig` | 1,560 | `Uush.Kernel`: partitions, swap, load average, cgroups, rlimits, process trees, interrupts, filesystems, kernel/system logs, caps, namespaces, boot info |
| `src/providers_dev.zig` | 1,841 | `Uush.Dev`: `$PATH`, executable lookup, Git diff/tag/remote, ELF parser, MIME types, INI/TOML, BLAKE3 duplicate finder, LOC counter, port test |
| `src/providers_pscompat.zig` | 1,344 | `Uush.Object`: `New-Object`, `Add-Member`, `Select-Expand`, ranges, timestamps, byte-size conversions, calendar, tree, diff, shell stats |
