# Contributing to `uush`

Thanks for contributing to **uush** — a deterministic, self-describing, **Linux-native object shell** written in **Zig 0.17.1**.

`uush` borrows `Verb-Noun`, `-Param`, and `$_` filter ergonomics for discoverability, but it is **not** a Windows `.ps1` emulator. All cmdlets, schemas, and safety guards should reflect real Linux semantics (`/proc`, `/sys`, `statfs(2)`, `AF_NETLINK`, OpenRC/systemd, Portage/dpkg/pacman, Flatpak, POSIX tools).

## Prerequisites

- **Linux** (`x86_64` primary target)
- **Zig 0.17.1+** (`build.zig.zon` sets `.minimum_zig_version = "0.17.1"`)
- **Python 3** (for `tests/gauntlet.py` and `scripts/gen-docs.py`)
- **`mandoc`** and **`groff`** (for linting and rendering `man/uush.1`)

## Build & Test

```sh
zig build test --summary all           # Zig unit tests
zig build -Doptimize=ReleaseFast       # Native ReleaseFast build (zig-unchained)
zig build -Dtarget=x86_64-linux -Doptimize=ReleaseFast -p zig-out-portable
python3 tests/gauntlet.py              # End-to-end QA & PTY gauntlet
mandoc -T lint man/uush.1              # Manpage lint (must exit 0 with no warnings)
bash -n install.sh                     # Installer syntax check
python3 scripts/gen-docs.py --check    # Verify docs/CMDLETS.md matches registry
```

## Repository Structure

```text
src/
  main.zig             CLI entrypoint (--version, --help, --no-rc, --no-banner, -c, script)
  root.zig             Library exports & test root
  types.zig            TypeId, TypeInfo, PropertyInfo, CmdletInfo, Value, Verb
  parser.zig           Tokenizer & pipeline parser
  control.zig          Control flow (&&, ||, ;), $(...) substitution, error formatting
  expr.zig             Filter/expression evaluator
  lang.zig             Variables, Measure/Group/ForEach/ConvertFrom-Json/Tee-Object
  format.zig           TIOCGWINSZ table fitting, scalar/list/wide/custom rendering
  shell.zig            REPL, rc loading, source, mixed pipelines, POSIX fallback, SIGINT
  ux.zig               Raw-mode line editor, history, Ctrl+R, Tab completion
  ricing.zig           Uush.Ricing (Set-Prompt, hooks, aliases, env, OSC 7/133, fuzzy suggest)
  cmdlets.zig          Unified reflection registry (all_cmdlet_lists, module_names, all_type_infos)
  providers_*.zig      Modular Linux-native cmdlet providers (17 modules total)
man/uush.1             Unix manpage
tests/gauntlet.py      End-to-end & interactive PTY QA gauntlet
examples/uushrc.example Starter ~/.uushrc configuration
install.sh             User-space build & install script
.github/               CI/Release workflows & issue/PR templates
```

Built-in modules registered in `src/cmdlets.zig` (`module_names`):
`Uush.Core`, `Uush.System`, `Uush.Filesystem`, `Uush.Language`, `Uush.Utility`, `Uush.Path`, `Uush.Admin`, `Uush.Hardware`, `Uush.LinuxHw`, `Uush.Shell`, `Uush.NetText`, `Uush.Desktop`, `Uush.Text`, `Uush.Kernel`, `Uush.Dev`, `Uush.Object`, `Uush.Ricing`.

## Adding a Reflected Cmdlet

Every cmdlet in `uush` is self-describing so `Get-Command`, `Get-Help`, `Get-Member`, and context-aware `Tab` completion (`-Param`, `$_.Property`) work automatically.

1. **Reuse or add a `TypeId` in `src/types.zig`:**
   If your cmdlet introduces a new structured output object, append a variant to `pub const TypeId`.

2. **Define a `TypeInfo` descriptor (if new type):**
   In the provider file (e.g. `src/providers_sys.zig`), define:
   ```zig
   pub const my_info_type: TypeInfo = .{
       .id = .my_info,
       .name = "Linux.MyInfo",
       .summary = "One-line description of the object.",
       .default_props = &.{ "Name", "Value" },
       .properties = &.{
           .{ .name = "Name", .type_name = "String", .doc = "Entry name" },
           .{ .name = "Value", .type_name = "Int64", .doc = "Measured value" },
       },
   };
   ```
   Register `&provider.my_info_type` in `all_type_infos` inside `src/cmdlets.zig`.

3. **Register a `CmdletInfo` descriptor:**
   Append an entry to the module's `*_cmdlets` slice:
   ```zig
   .{
       .verb = .Get,
       .noun = "MyInfo",
       .full_name = "Get-MyInfo",
       .aliases = &.{"gmi"},
       .summary = "Reads live my-info entries from /proc.",
       .params = &.{
           .{ .name = "Name", .short = 'n', .type_name = "String", .positional = 0, .doc = "Wildcard filter" },
       },
       .output_type = .my_info,
       .example = "Get-MyInfo -Name foo*",
   },
   ```
   Ensure no cmdlet name or alias collides (case-insensitively) with any existing entry — the unit test in `src/cmdlets.zig` enforces uniqueness.

   If creating a **new provider module**, also:
   - Import it in `src/root.zig` and `src/cmdlets.zig`.
   - Append its `*_cmdlets` slice to `all_cmdlet_lists` and its module name to `module_names` in `src/cmdlets.zig`.
   - Call its `execute(...)` dispatcher in `executeCmdlet` in `src/cmdlets.zig`.

4. **Implement execution and unit tests:**
   Handle `full_name` in the provider's `execute(...)` function and add `test "..."` blocks covering normal output, empty input, and edge cases.

5. **Update registry counts & regenerate docs:**
   - Update the expected cmdlet/module counts in the registry test in `src/cmdlets.zig` and in `tests/gauntlet.py` if cmdlet count changed.
   - Regenerate `docs/CMDLETS.md` via `python3 scripts/gen-docs.py` (when present) and verify with `--check`.
   - Update `man/uush.1` if user-facing behavior or modules changed.

## Code Style & Safety Guidelines

- **Arena per command:** allocate transient pipeline values from the command arena; use `backing` allocator only for persistent session state (`vars`, `aliases`, `hooks`, `prompt_cfg`).
- **Zero-panic error handling:** handle missing `/proc`/`/sys` files, permission errors, and malformed inputs gracefully without crashing the interactive shell.
- **Safety guards:** keep destructive operations guarded (`Stop-Process` refuses PID `<= 1`, `Remove-Item` refuses `/`, `.`, `..`, support `-WhatIf` for destructive actions where applicable).
- **Minimal external assumptions:** prefer direct Linux kernel/file APIs over shelling out to external binaries.
- **Formatter:** run `zig fmt src/` before opening a PR.

## Pre-PR Checklist

- [ ] `zig fmt --check src/`
- [ ] `zig build test --summary all`
- [ ] `zig build -Doptimize=ReleaseFast --summary all`
- [ ] `python3 tests/gauntlet.py`
- [ ] `mandoc -T lint man/uush.1`
- [ ] `bash -n install.sh`
- [ ] `python3 scripts/gen-docs.py --check`
