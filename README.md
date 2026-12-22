<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./assets/uush-banner-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="./assets/uush-banner-light.svg">
  <img alt="uush — UU-Shell: Linux-Native Object Shell" src="./assets/uush-banner-dark.svg" width="760">
</picture>

*Like UU-Matter from IC2: universal, shapeless data that materializes into any object on your Linux system.*

<p>
  <a href="https://github.com/dathveda2-dev/uush/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/dathveda2-dev/uush/actions/workflows/ci.yml/badge.svg"></a>
  <a href="https://github.com/dathveda2-dev/uush/releases"><img alt="Latest Release" src="https://img.shields.io/github/v/release/dathveda2-dev/uush?color=8B5CF6&label=release"></a>
  <a href="https://ziglang.org/"><img alt="Zig 0.17.1" src="https://img.shields.io/badge/zig-0.17.1-F7A41D?logo=zig&logoColor=white"></a>
  <a href="./docs/CMDLETS.md"><img alt="207 reflected cmdlets" src="https://img.shields.io/badge/cmdlets-207%20reflected-8B5CF6"></a>
  <a href="#architecture"><img alt="1.8 ms startup" src="https://img.shields.io/badge/startup-1.8%20ms-10B981"></a>
  <a href="./LICENSE"><img alt="MIT License" src="https://img.shields.io/badge/license-MIT-C026D3"></a>
</p>

[Quickstart](#quickstart) · [Examples](#examples) · [Ricing](./docs/RICING.md) · [All 207 Cmdlets](./docs/CMDLETS.md) · [Architecture](./docs/ARCHITECTURE.md) · [Manpage](./man/uush.1)

</div>

<p align="center">
  <img src="./assets/terminal-showcase.svg" alt="uush interactive terminal session showing typed Linux pipelines" width="840">
</p>

**`uush` (UU-Shell)** is a deterministic, self-describing, **Linux-native object shell** written in **Zig 0.17.1**. It pairs typed Linux kernel and userspace introspection with familiar `Verb-Noun` / `-Param` / `$_` object-pipeline ergonomics, real shell control flow, live streaming search, and first-class terminal ricing—compiled down to a single **2.7 MB** native binary.

---

## What makes `uush` different?

- **Linux-native object pipelines:** Direct structured readers for `/proc`, `/sys`, `AF_NETLINK`, DMI, DRM, `statfs(2)`, **OpenRC / systemd**, **Portage / dpkg / pacman**, and **Flatpak**—no fragile `awk`/`grep`/`sed` scraping.
- **Live runtime reflection:** Every cmdlet, alias, parameter, and output type is self-describing at runtime via `Get-Module`, `Get-Command`, `Get-Member`, `Get-Help`, `Get-Alias`, and `Get-Verb` (**207 cmdlets · 261 aliases · 108 types**).
- **1.8 ms startup & 2.7 MB binary:** Single-threaded Zig 0.17.1 `ReleaseFast` build with full LTO, native CPU tuning, zero GC, and zero runtime VM.
- **Real Linux shell ergonomics:** `&&`, `||`, `;`, nested `$(...)` command substitution, `>` / `>>` redirection, live mutable `export`/`unset` and `alias`/`unalias`, `~/.uushrc` with `source`, O(depth)-RAM streaming recursive walks, and instant `Ctrl+C` cancellation.
- **First-class ricing:** Auto-detected **Starship** multi-line and right prompts, **Oh-My-Posh**, native **zoxide** (`z`, `zi`, typed `Get-Zoxide` + automatic directory tracking), `PreCmd`/`ChPwd`/`PreExec` hooks, and native **OSC 7 / OSC 133** semantic prompt marks for Kitty, Ghostty, WezTerm, Alacritty, Foot, and Konsole.
- **Seamless POSIX fallback:** Smart short aliases (`ls`, `uname`, `git`), `!cmd` raw bypass, mixed external ↔ object pipelines (`ip -j addr | ConvertFrom-Json`), terminal-width auto-fitting tables, and Levenshtein fuzzy typo suggestions.

## Quick Comparison

| Capability | `uush` | Bash / Zsh | Nushell | PowerShell |
| :--- | :---: | :---: | :---: | :---: |
| **Typed object pipelines** | Native Linux structs | Text streams | Structured tables | .NET objects |
| **Cold startup time** | **~1.8 ms** | ~3–15 ms | ~30–80 ms | ~200–500 ms |
| **Binary / runtime footprint** | **2.7 MB static-style** | Small | ~40 MB | ~100+ MB (.NET) |
| **Live cmdlet & type reflection** | `Get-Member` / `Get-Command` | No | Partial | Yes |
| **Linux-native `/proc`, `AF_NETLINK`, OpenRC/Portage** | Built-in | External tools | Mostly external | External / limited |

See [`docs/COMPARISON.md`](./docs/COMPARISON.md) for a detailed feature and workflow breakdown.

---

## Quickstart

### Install from source (Zig 0.17.1+)

```sh
git clone https://github.com/dathveda2-dev/uush.git
cd uush
./install.sh
```

Or build the optimized release binary directly:

```sh
zig build -Doptimize=ReleaseFast
./zig-out/bin/uush
```

Release builds enable `.cpu_model = .native`, `exe.lto = .full`, `.single_threaded = true`, `.strip = true`, and `.omit_frame_pointer = true`.

### Prebuilt Linux releases

Download prebuilt Linux binaries from [GitHub Releases](https://github.com/dathveda2-dev/uush/releases).

### Read the manpage

```sh
man uush              # after ./install.sh
man -l man/uush.1     # directly from the repo
```

> If `man uush` does not find the installed page, add your install prefix's man directory to `MANPATH` (e.g., `export MANPATH="$HOME/.local/share/man:$MANPATH"`).

### Run the tests

```sh
zig build test
python3 tests/gauntlet.py
```

---

## Examples

### System & Hardware Introspection

```sh
# DMI, OS, CPU, and RAM summary
Get-HardwareInfo | Format-List

# Top 8 memory-hungry processes
Get-Process | Sort-Object -Property MemoryBytes -Descending | Select-Object -First 8

# Live thermal sensors and kernel sysctls
Get-Thermal | Format-Table
Get-Sysctl kernel.ostype
```

### Live Streaming Filesystem Search

```sh
# Streams immediately in O(depth) RAM; skips virtual fs under / and stops cleanly on Ctrl+C
Get-ChildItem -Recurse -Force / | Select-Object -First 20

# Find duplicate files with BLAKE3 hashing
Find-DuplicateFile -Path ~/Downloads

# Directory tree and Zig LOC breakdown
Get-Tree -Path src -Depth 1
Get-LineCount -Path src
```

### Networking & Binary Analysis

```sh
# Netlink IP addresses & listening sockets mapped to PIDs
Get-NetIPAddress | Format-Table
Get-Port | Sort-Object -Property Port

# Inspect an ELF binary directly
Get-ElfInfo zig-out/bin/uush | Format-List
Get-FileHash -Path zig-out/bin/uush -Algorithm BLAKE3
```

### Mixed POSIX ↔ Object Pipelines

```sh
# Parse JSON from any Linux CLI straight into typed pipeline objects
ip -j addr | ConvertFrom-Json | Select-Object -Property ifname, operstate

# Filter, sort, and export structured results
Get-Package | Where-Object { $_.Name -like '*zig*' } | Export-Csv -Path packages.csv

# Bypass object dispatch explicitly when you want raw POSIX execution
!uname -a
```

### Control Flow & Scripting

```sh
# Conditional chaining and nested command substitution
export GREETING="hello" && Write-Output "$env:GREETING $(whoami)"
false && Write-Output skipped || Write-Output recovered

# Transform ranges and strings inline
Get-Range 1 10 | ForEach-Object { $_ * $_ } | Join-String -Separator ", "

# Run standalone scripts or reload config live
uush script.uush
source ~/.uushrc
```

---

## Shell Ricing (`~/.uushrc`)

`uush` loads `~/.uushrc` and `~/.config/uush/init.uush` on startup, auto-detects **Starship**, and emits **OSC 7 / OSC 133** terminal integration marks out of the box.

```sh
# Use Starship multi-line + right prompt (or -OhMyPosh / -Builtin / -Command "...")
Set-Prompt -Starship -RightCommand starship

# Native zoxide (`z`, `zi`, `Get-Zoxide`) auto-tracks `cd` when zoxide is on $PATH
# (set `export UUSH_NO_ZOXIDE=1` to opt out)

# User aliases & live environment exported to child processes
alias ll 'Get-ChildItem -Force'
alias gs 'Get-GitStatus'
export EDITOR=nvim
```

See [`examples/uushrc.example`](./examples/uushrc.example) and [`docs/RICING.md`](./docs/RICING.md) for Starship, Oh-My-Posh, zoxide, hook, and terminal emulator recipes.

---

## 17 Built-in Reflected Modules

All **207 cmdlets**, **261 aliases**, and **108 typed object schemas** are discoverable live via `Get-Module`, `Get-Command -Module <Name>`, `Get-Member`, and `Get-Help <Cmdlet>`:

| Module | Cmdlets | Aliases | Focus |
| :--- | ---: | ---: | :--- |
| `Uush.Core` | 15 | 20 | Pipeline engine, filtering, sorting, grouping, reflection (`Get-Command`, `Get-Member`, `Get-Help`) |
| `Uush.System` | 7 | 13 | Processes, services, network adapters, mounts, disk usage, journal/logs |
| `Uush.Filesystem` | 11 | 23 | Streaming file walks, read/write/copy/move/remove, search, file metadata |
| `Uush.Language` | 9 | 11 | Session variables, types, script execution, expressions, evaluation |
| `Uush.Utility` | 17 | 19 | Date/uptime, UUID, BLAKE3/SHA256 hashing, CSV/JSON/HTML, formatting, `Out-Null` |
| `Uush.Path` | 13 | 16 | Path manipulation, `Push`/`Pop-Location`, archive compression & extraction |
| `Uush.Admin` | 14 | 17 | Users/groups, `AF_NETLINK` IPs, routes, DNS, packages, OpenRC/systemd actions, `Get-Module` |
| `Uush.Hardware` | 14 | 15 | Host metadata, hex/Base64/JSON tools, `hwmon` thermals, PCI & USB enumeration |
| `Uush.LinuxHw` | 10 | 14 | DMI hardware info, CPU/memory/GPU/DRM displays, sysctls, perf counters, locale |
| `Uush.Shell` | 12 | 13 | Verbs, version, history, variable clearing, streams, `Read-Host`, `Format-Wide`/`Custom` |
| `Uush.NetText` | 14 | 17 | Adapter stats, `/etc/hosts`, ACLs, open FDs, XML/YAML/JSON formatting, `Join-String` |
| `Uush.Desktop` | 10 | 11 | Flatpak, listening ports → PIDs, Git log/branches/status, shell microbenchmarks |
| `Uush.Text` | 14 | 15 | `Skip`/`Reverse`, string trimming/casing/editing, URL & hex codecs, hashes, passwords |
| `Uush.Kernel` | 14 | 18 | Load average, rlimits, process trees, boot/UEFI info, capabilities, namespaces |
| `Uush.Dev` | 12 | 15 | ELF inspector, MIME detection, executable lookup, LOC counter, BLAKE3 duplicate finder |
| `Uush.Object` | 10 | 11 | Dynamic objects, `Add-Member`, size conversion, Unicode `Get-Tree`, calendar, RSS stats |
| `Uush.Ricing` | 11 | 13 | Prompt modes, native zoxide (`z`/`zi`/`Get-Zoxide`), `PreCmd`/`ChPwd`/`PreExec` hooks, env & aliases |
| **Total** | **207** | **261** | **108 reflected object types** |

Browse every cmdlet, signature, alias, and example in [`docs/CMDLETS.md`](./docs/CMDLETS.md).

---

## Architecture

```mermaid
flowchart LR
    Input["REPL / Script / -c"] --> Parser["Lexer & Parser<br/>(pipes, &&, ||, $(...))"]
    Parser --> Dispatch["Reflected Dispatcher<br/>(207 cmdlets · 261 aliases · POSIX fallback)"]
    Dispatch --> Providers["17 Linux Providers<br/>(/proc · /sys · AF_NETLINK · ELF · Git)"]
    Dispatch --> Exec["External Process Runner<br/>(live env · mixed JSON pipelines)"]
    Providers --> Stream["Typed Value Stream<br/>(O(depth) RAM · Ctrl+C safe)"]
    Exec --> Stream
    Stream --> Format["TIOCGWINSZ Renderer<br/>(Table · List · Wide · Custom · JSON/YAML/CSV)"]
    Format --> Term["Terminal / Pipe<br/>(Starship · OSC 7/133)"]
```

Dive deeper in [`docs/ARCHITECTURE.md`](./docs/ARCHITECTURE.md) and [`SPEC.md`](./SPEC.md).

---

## Documentation

- [`docs/CMDLETS.md`](./docs/CMDLETS.md) — Complete reference for all 207 cmdlets
- [`docs/RICING.md`](./docs/RICING.md) — Starship, Oh-My-Posh, zoxide, hooks, and terminal integration
- [`docs/ARCHITECTURE.md`](./docs/ARCHITECTURE.md) — Internal pipeline, reflection, and streaming design
- [`docs/COMPARISON.md`](./docs/COMPARISON.md) — Detailed comparison against Bash, Zsh, Nushell, and PowerShell
- [`man/uush.1`](./man/uush.1) — Complete Unix manual page (`mandoc -T lint` clean)
- [`SPEC.md`](./SPEC.md) — Formal language and runtime specification

## Contributing & Project Info

- [`CONTRIBUTING.md`](./CONTRIBUTING.md) — Development setup, coding conventions, and PR workflow
- [`CHANGELOG.md`](./CHANGELOG.md) — Release history and notes
- [`SECURITY.md`](./SECURITY.md) — Vulnerability reporting policy

## License

Licensed under the [MIT License](./LICENSE).
