# `uush` — UU-Shell

> *Like UU-Matter from IC2: universal, shapeless data that materializes into any object on your system.*

`uush` is a deterministic, self-describing, **object-based Linux shell** written in **Zig 0.17.1** (`zig-unchained`). It brings PowerShell's introspection model (`Verb-Noun`, `Get-Command`, `Get-Member`, `Get-Help`, typed parameter binding, `$_.` reflection completion, and PowerShell syntax) natively to Linux using direct OS providers (`/proc`, `/sys`, syscalls, `statfs(2)`, and OpenRC/systemd) with seamless POSIX interop and mixed pipelines.

See [`SPEC.md`](./SPEC.md) for the full architecture and roadmap.

## Highlights (`v0.2.0`)
- **41 reflected `Verb-Noun` cmdlets** across 18 typed OS & shell object models:
  - **Self-Discovery:** `Get-Command` (`gcm`), `Get-Member` (`gm`), `Get-Help` (`help`)
  - **OS & Kernel (direct `/proc`, `/sys`, `statfs(2)`):** `Get-Process` (`ps`), `Stop-Process` (`spps`, with `-WhatIf` & PID ≤ 1 safety guard), `Get-NetAdapter` (`gna`), `Get-NetConnection` (`gnc`), `Get-Disk` (`gdisk`), `Get-Mount` (`gmount`), `Get-SystemInfo` (`sysinfo`), `Get-Service` (`gsv`, native OpenRC & systemd)
  - **Filesystem & Search:** `Get-ChildItem` (`ls`, `-Recurse`, `-Filter`, `-Force`, `-File`, `-Directory`), `Get-Item` (`gi`), `Get-Content` (`cat`, `-Head`, `-Tail`), `Set-Content`, `Add-Content`, `Select-String` (`sls`), `New-Item`, `Remove-Item` (with `/`/`.`/`..` safety guards), `Copy-Item`, `Move-Item`, `Test-Path`, `Get-Location` (`pwd`), `Set-Location` (`cd`), `Get-Env` (`env`)
  - **Language & Data Pipelines:** `Where-Object` (`where`, `?`), `Select-Object` (`select`, `-First`, `-Last`, `-Unique`), `Sort-Object` (`sort`), `Measure-Object` (`measure`), `Group-Object` (`group`), `ForEach-Object` (`foreach`, `%`), `Tee-Object` (`tee`), `Write-Output` (`echo`), `Get-Variable`/`Set-Variable`/`Remove-Variable`, `Format-Table`/`Format-List`, `ConvertTo-Json`/`ConvertFrom-Json`
- **Session variables & chaining:** `$procs = Get-Process`, `$lim = 500MB`, `$env:PATH`, `$?`, `$LASTEXITCODE`, `;` statement chaining, `>` / `>>` redirection.
- **Mixed external ↔ object pipelines:** `ip -j addr | ConvertFrom-Json | Select-Object ifname, operstate` and `Get-Process | grep zig`.
- **Smart POSIX fallback:** `ls -la`, `uname -sr`, `git status`, or explicit `!cmd` fall through cleanly to native POSIX binaries.
- **Interactive UX:** Raw-mode line editor with prompt protection, live UU-Matter syntax highlighting, persistent `~/.uush_history` + `Ctrl+R` reverse search, and context-aware Tab completion (cmdlets, `-Params`, `$_.Properties`, `$env:`, nested paths, and `$PATH` binaries).

## Example Session

```powershell
uush> Get-Command -Verb Get
uush> $lim = 100MB
uush> Get-Process | Where-Object { $_.MemoryBytes -gt $lim } | Sort-Object -Property MemoryBytes -Descending | Select-Object -First 5 Pid, Name, MemoryBytes
uush> Get-Service | Group-Object -Property Status
uush> Get-Mount | Sort-Object -Property UsePercent -Descending
uush> ip -j addr | ConvertFrom-Json | Select-Object ifname, operstate
```

## Build & Test (`zig-unchained`)

Requires **Zig 0.17.1+**.

```sh
zig build -Doptimize=ReleaseFast
zig build test
python3 tests/gauntlet.py
```

Release builds use `.cpu_model = .native`, `exe.lto = .full`, `.single_threaded = true`, `.strip = true`, and `.omit_frame_pointer = true`.

## License

MIT
