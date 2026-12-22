# `uush` — UU-Shell

> *Like UU-Matter from IC2: universal, shapeless data that materializes into any object on your system.*

`uush` is a deterministic, self-describing, **Linux-native object shell** written in **Zig 0.17.1** (`zig-unchained`). It combines structured, typed Linux introspection (`/proc`, `/sys`, `/sys/class/dmi`, `/sys/class/drm`, `statfs(2)`, `AF_NETLINK`, OpenRC/systemd, Portage/dpkg/pacman, and Flatpak) with real Linux shell ergonomics (`&&`, `||`, `;`, `$(...)`, `export`/`unset`, `alias`/`unalias`, `~/.uushrc`, `source`, live streaming recursive walks, `Ctrl+C` cancellation) and first-class ricing support (**Starship**, **Oh-My-Posh**, **zoxide**, **OSC 7 / OSC 133**).

*(Note: `uush` uses `Verb-Noun` + `-Param` + `$_` filter ergonomics inspired by PowerShell, but is a **Linux-native object shell**—not a Windows `.ps1` emulator.)*

See [`man/uush.1`](./man/uush.1) (`man uush`) and [`SPEC.md`](./SPEC.md) for full documentation.

## Highlights (`v0.6.0` — 204 Linux-Native Reflected Cmdlets)
- **First-class Shell Ricing & Terminal Integration (`Uush.Ricing`):**
  - **Starship auto-detection:** automatically runs `starship prompt` (`STARSHIP_SHELL=uush`, `--status`, `--cmd-duration`, `--terminal-width`, `--path`) with full multi-line prompt support and right prompts (`Set-Prompt -Starship | -OhMyPosh | -Builtin | -Command "..." | -RightCommand "..."`).
  - **RC files & Hooks:** loads `~/.uushrc` and `~/.config/uush/init.uush` (reloaded live with `source`), plus `PreCmd`, `ChPwd` (e.g. `zoxide add "$PWD"`), and `PreExec` hooks via `Set-Hook`.
  - **Live Mutable Environment & User Aliases:** `export FOO=bar` (`Set-Env`), `unset FOO` (`Remove-Env`), `alias ll='Get-ChildItem -Force'` (`Set-Alias`), `unalias ll` (`Remove-Alias`) — propagated to all child processes.
  - **OSC 7 & OSC 133:** native semantic prompt marks & cwd tracking for Kitty, Ghostty, WezTerm, Alacritty, Foot, and Konsole.
- **Real Linux Shell Control Flow:** `&&`, `||`, `;`, nested `$(...)` command substitution, `>` / `>>` redirection, mixed external ↔ object pipelines (`ip -j addr | ConvertFrom-Json`), smart POSIX short-alias fallback (`ls -la`, `uname -sr`, `git status`), `!cmd` POSIX bypass, and Levenshtein fuzzy typo suggestions (`Did you mean 'Get-Process'?`).
- **Live O(depth)-RAM Streaming:** `Get-ChildItem -Recurse -Force /` streams entries immediately as discovered (skipping `/proc`, `/sys`, `/dev`, `/run` when recursing from `/`) and cancels cleanly on `Ctrl+C` or `| Select-Object -First N`.
- **204 reflected cmdlets across 17 modules & 107 typed object schemas** (`Get-Module`, `Get-Command -Module ...`, `Get-Member`, `Get-Help`, `Get-Alias`, `Get-Verb`).
- **Terminal-aware rendering:** `TIOCGWINSZ` auto-fitting with `…` truncation, right-aligned numbers/sizes, zero trailing-space wrapping, and clean line-by-line scalar output.
- **Complete Unix Manpage:** `man/uush.1` (`mandoc -T lint` clean).

## Example `~/.uushrc` (Starship + zoxide)

```sh
# Use Starship (auto-detected if installed) + right prompt
Set-Prompt -Starship -RightCommand starship

# Track directories in zoxide on every cd
Set-Hook -Event ChPwd -Command 'zoxide add "$PWD"'

# User aliases & environment
alias ll 'Get-ChildItem -Force'
alias gs 'Get-GitStatus'
export EDITOR=nvim
```

## Example Session

```sh
uush> Get-Module
uush> Get-HardwareInfo | Format-List
uush> Get-ChildItem -Recurse -Force / | Select-Object -First 20
uush> Get-Port | Sort-Object -Property Port
uush> Get-ElfInfo zig-out/bin/uush | Format-List
uush> export GREETING="hello" && Write-Output "$env:GREETING $(whoami)"
uush> Get-Range 1 10 | ForEach-Object { $_ * $_ } | Join-String -Separator ", "
```

## Build, Install & Test (`zig-unchained`)

Requires **Zig 0.17.1+**.

```sh
zig build -Doptimize=ReleaseFast
zig build test
python3 tests/gauntlet.py
man -l man/uush.1
```

Release builds use `.cpu_model = .native`, `exe.lto = .full`, `.single_threaded = true`, `.strip = true`, and `.omit_frame_pointer = true`.

## License

MIT
