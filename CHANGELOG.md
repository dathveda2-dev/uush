# Changelog

All notable changes to `uush` are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versioning follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.7.1] - 2026-12-23

### Fixed
- **Multi-row wrapped line editing (`src/ux.zig`):** Track physical `cursor_row` and `max_row` across `redraw()`, `renderCompletionMenu()`, `clearCompletionMenu()`, `redrawSearch()`, `handleTab()`, Enter, and Ctrl+C so editing or backspacing commands longer than the terminal width clears and redraws cleanly in place without duplicating lines into scrollback.
- Added exact column-multiple (`end_col % cols == 0`) xterm deferred-wrap resolution and multi-row cursor movement for Left/Right/Home/End/Ctrl+A/Ctrl+E, plus unit test coverage.

## [0.7.0] - 2026-12-23

### Added
- **Bare-Metal Multi-Threaded `Get-ChildItem` (`ls` / `dir` / `gci`) Engine (`src/providers_fs.zig`):**
  - Direct single-buffer fast-path (`fastFlatChildItem` + `scanFlatDirLinux`) for non-recursive `ls` eliminating per-entry `Value`/`Field` heap cloning, with pre-stat `-Filter`/`Where-Object` filtering, fast struct sorting, and zero-alloc direct table/JSON rendering.
  - Cooperative 16-thread work-stealing directory sizer (`computeDirSizeLinux`) with raw `getdents64`, relative `openat(dir_fd, name)`, lazy `stx.nlink > 1` hardlink dedup, and Pass-1 subdirectory fan-out that aborts capped trees (`> 16,384` entries) before wasting `statx` calls (**8.8× faster** on `/usr` and multi-repo workspaces).
  - Cache-line-isolated (`align(64)`) recursive streaming (`parallelStreamChildItem`) with thread-local emitted counters (zero per-file atomic contention), relative `openat` pre-opened DFS descriptors, and hoisted path prefixes (**~20× faster** than GNU `ls -lR`, **1.6× faster** than `fd` on filtered recursive searches).
  - Also available as a standalone zero-dependency CLI tool: [`uu-find` (`uufind`)](https://github.com/dathveda2-dev/uu-find).
- **Interactive Tab Completion Menu (`src/ux.zig`):** Contextual Fish/Zsh-style candidate menu with live cmdlet, parameter, and property documentation.
- **DarkMatter Object Protocol (`src/format.zig`):** Framed `OSC 7337;obj;...` structured JSON emission for DarkMatter terminal integration.
- **Background Update Checker (`src/update.zig`):** Non-blocking cached GitHub release check (`--check-update-bg`) with silent up-to-date startup and concise upgrade notice when newer releases are available.
- **Native Zoxide Integration (`src/ricing.zig`):** `z`, `zi`, typed `Get-Zoxide`/`zq`, automatic directory tracking on `cd`, and `cd -` / `$OLDPWD`.

### Changed
- Enabled multi-threaded executable builds in `build.zig` (`single_threaded = false`) for parallel filesystem engines.
- Bumped reflected version to `0.7.0` (208 Linux-native cmdlets across 17 modules) and expanded `tests/gauntlet.py` to 140 checks.

## [0.6.0] - 2026-12-22

### Added
- **Ricing & terminal integration (`Uush.Ricing` / `src/ricing.zig`):**
  - `Set-Prompt` / `Get-Prompt` supporting auto-detected **Starship** (`STARSHIP_SHELL=uush`, multi-line + right prompt), **Oh-My-Posh**, custom command templates (`{status}`, `{duration}`, `{cols}`, `{cwd}`), and builtin prompt mode.
  - Lifecycle hooks (`Set-Hook` / `Get-Hook`) for `PreCmd`, `ChPwd` (e.g. `zoxide add "$PWD"`), and `PreExec`.
  - Persistent user aliases (`Set-Alias` / `alias`, `Remove-Alias` / `unalias`) with single-pass cycle-safe expansion.
  - Live mutable environment variables (`Set-Env` / `export`, `Remove-Env` / `unset`) propagated to child processes.
  - Native **OSC 7** working-directory and **OSC 133** semantic prompt/command markers.
  - Levenshtein fuzzy typo suggestions (e.g. `Get-Procss` → `Did you mean 'Get-Process'?`).
- **Control flow & script ergonomics (`src/control.zig`):** `&&`, `||`, nested `$(...)` command substitution, `~/.uushrc` & `~/.config/uush/init.uush` startup loading, `source` command, script execution (`uush script.uush`), `--no-rc`, `--no-banner`, `--version`, `--help`.
- **Live streaming & `Ctrl+C`:** `O(depth)`-RAM streaming `Get-ChildItem -Recurse` with automatic virtual FS skipping on `/` (`/proc`, `/sys`, `/dev`, `/run`), immediate early-stop on `| Select-Object -First N`, and clean `SIGINT` cancellation.
- **Manpage:** complete `man/uush.1` (`mandoc -T lint` clean), installed to `share/man/man1/uush.1` by `build.zig`.

### Changed
- Replaced Windows-oriented CIM naming with pure Linux-native hardware introspection (`src/providers_cim.zig` → `src/providers_hw.zig`, `Uush.LinuxHw`).
- Expanded reflected cmdlet registry to **204 Linux-native cmdlets across 17 modules** (`$UushVersion` reports `0.6.0`).
- Expanded `tests/gauntlet.py` with v0.6.0 shell, ricing, hook, Starship PTY, and manpage lint checks.

## [0.5.0] - 2026-12-22

### Added
- Expanded to **200 reflected cmdlets across 16 modules (107 object types)** with 8 new provider modules:
  - `src/providers_cim.zig` (later renamed to `src/providers_hw.zig` in `v0.6.0`)
  - `src/providers_pscore.zig`, `src/providers_net_text.zig`, `src/providers_desktop.zig`
  - `src/providers_text.zig`, `src/providers_sys2.zig`, `src/providers_dev.zig`, `src/providers_pscompat.zig`
- Flatpak package enumeration in `Get-Package`.
- Expanded `tests/gauntlet.py` to 131 checks covering all new modules and cold-start benchmarks.

### Fixed
- Dynamic table columns and prevented `AppId` suffix false-match during `Pid` alignment (`src/format.zig`).

## [0.3.0] - 2026-12-22

*(Note: `v0.4.0` was skipped in commit history.)*

### Added
- Expanded to **100 reflected cmdlets across 8 modules (43 object types)** with 4 new provider modules:
  - `src/providers_util.zig` (date, uptime, GUID, hashing, CSV/HTML, output helpers)
  - `src/providers_path.zig` (path helpers, push/pop location, archives, history)
  - `src/providers_admin.zig` (users, groups, Netlink IPs, routes, DNS, packages, services, modules, aliases)
  - `src/providers_extra.zig` (host, timezone, hex/base64, JSON validation, battery/thermal/PCI/USB)
- Scalar rendering improvements in `src/format.zig`.
- Expanded `tests/gauntlet.py` to 72 checks.

## [0.2.0] - 2026-12-22

### Added
- **41 reflected cmdlets** across OS, filesystem, language, and UX providers (`src/providers_sys.zig`, `src/providers_fs.zig`, `src/lang.zig`, `src/ux.zig`).
- Mixed external ↔ cmdlet pipelines (`ip -j addr | ConvertFrom-Json`, `Get-Command | grep ...`).
- Initial 43-check end-to-end QA gauntlet (`tests/gauntlet.py`).
- Recursive directory sizes, `TIOCGWINSZ` terminal-aware table fitting, right-aligned sizes, and sorted compact `Get-ChildItem`.

### Fixed
- Ignored Python `__pycache__` in `.gitignore`.

## [0.1.0] - 2026-12-22

### Added
- Initial `uush` Zig scaffold, MIT `LICENSE`, `SPEC.md`, and `build.zig.zon`.
- Upgraded toolchain configuration to **Zig 0.17.1** (`zig-unchained`: `ReleaseFast`, native CPU, full LTO, single-threaded, stripped, omit frame pointer).
- Interactive `uush` subshell, reflection registry, PowerShell-style filter pipeline (`src/cmdlets.zig`, `src/expr.zig`, `src/format.zig`, `src/parser.zig`, `src/shell.zig`, `src/types.zig`), and GitHub startup banner.
- Raw-mode line editor with prompt protection, command history, and reflection-driven `Tab` completion.
