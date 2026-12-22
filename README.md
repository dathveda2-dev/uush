# `uush` — UU-Shell

> *Like UU-Matter from IC2: universal, shapeless data that materializes into any object on your system.*

`uush` is a deterministic, self-describing, **object-based Linux shell** written in **Zig 0.17.1** (`zig-unchained`). It brings PowerShell's introspection model (`Verb-Noun`, `Get-Command`, `Get-Member`, `Get-Help`, `Get-Alias`, `Get-Module`, typed parameter binding, `$_.` reflection completion, and PowerShell syntax) natively to Linux using direct OS providers (`/proc`, `/sys`, syscalls, `statfs(2)`, `AF_NETLINK`, OpenRC/systemd, and Gentoo Portage/dpkg/pacman) with seamless POSIX interop and mixed pipelines.

See [`SPEC.md`](./SPEC.md) for the full architecture and roadmap.

## Highlights (`v0.3.0` — 100 Reflected PowerShell Cmdlets)
- **100 reflected `Verb-Noun` cmdlets** across **8 provider modules** and **43 typed object schemas**:
  - **Core & Discovery (15):** `Get-Command`, `Get-Member`, `Get-Help`, `Get-Process`, `Get-Location`, `Set-Location`, `Get-Env`, `Where-Object`, `Select-Object`, `Sort-Object`, `Format-Table`, `Format-List`, `ConvertTo-Json`, `Clear-Host`, `Write-Warning`
  - **OS & Kernel (7):** `Get-NetAdapter`, `Get-NetConnection`, `Get-Disk`, `Get-Mount` (`statfs(2)`), `Get-SystemInfo`, `Get-Service` (OpenRC & systemd), `Stop-Process` (`-Force`, `-WhatIf`, PID ≤ 1 guard)
  - **Filesystem & Content (11):** `Get-ChildItem` (recursive dir sizes, `-TotalSize`, `-Recurse`, `-Filter`, `-Force`, `-File`, `-Directory`, dirs-first sorted), `Get-Item`, `Get-Content` (`-Head`/`-Tail`), `Set-Content`, `Add-Content`, `Select-String`, `New-Item`, `Remove-Item` (safety guards), `Copy-Item`, `Move-Item`, `Test-Path`
  - **Language & Pipelines (9):** `Get-Variable`, `Set-Variable`, `Remove-Variable`, `Write-Output`, `Measure-Object`, `Group-Object`, `ForEach-Object`, `ConvertFrom-Json`, `Tee-Object`
  - **Utility & Data (17):** `Get-Date`, `Get-Uptime`, `Get-Random`, `Start-Sleep`, `Get-FileHash` (SHA256/512/1/MD5/BLAKE3), `Get-Unique`, `Compare-Object`, `ConvertTo-Csv`/`ConvertFrom-Csv`, `Export-Csv`/`Import-Csv`, `ConvertTo-Html`, `Out-File`, `Out-Null`, `Out-String`, `Write-Host`, `New-Guid`
  - **Path, Navigation & Archive (13):** `Split-Path`, `Join-Path`, `Resolve-Path`, `Push-Location`/`Pop-Location`, `Clear-Content`, `Rename-Item`, `Get-ItemProperty`, `Set-ItemProperty` (`chmod`), `New-Symlink`, `Compress-Archive`/`Expand-Archive`, `Get-History`
  - **Admin, Network & Packages (14):** `Get-LocalUser`, `Get-LocalGroup`, `Get-NetRoute`, `Get-NetIPAddress` (`AF_NETLINK`), `Test-NetConnection`, `Resolve-DnsName`, `Invoke-WebRequest`, `Invoke-RestMethod`, `Get-Package` (Portage/dpkg/pacman), `Start-Service`/`Stop-Service`/`Restart-Service` (`-WhatIf`), `Get-Module`, `Get-Alias`
  - **Process, Encoding & Hardware (14):** `Get-Host`, `Get-TimeZone`, `Start-Process`, `Wait-Process`, `Format-Hex`, `ConvertTo-Base64`/`ConvertFrom-Base64`, `Test-Json`, `Get-Clipboard`/`Set-Clipboard` (Wayland/X11), `Get-Battery`, `Get-Thermal` (`hwmon`), `Get-PciDevice`, `Get-UsbDevice`
- **Terminal-aware formatting:** `TIOCGWINSZ` auto-fitting with `…` truncation, right-aligned numbers/sizes, zero trailing-space wrapping.
- **Session variables, chaining & mixed pipelines:** `$procs = Get-Process`, `$lim = 100MB`, `$env:PATH`, `$?`, `$LASTEXITCODE`, `;`, `>` / `>>`, `ip -j addr | ConvertFrom-Json`, and smart POSIX short-alias fallback (`ls -la`, `uname -sr`, `git status`, `!cmd`).
- **Interactive UX:** Raw-mode prompt protection, live UU-Matter syntax highlighting, persistent `~/.uush_history` + `Ctrl+R`, and context-aware Tab completion (all 100 cmdlets, `-Params`, `$_.Properties`, `$env:`, nested paths, and `$PATH` binaries).

## Example Session

```powershell
uush> Get-Module
uush> Get-Command | Measure-Object
uush> Get-Package -Name *zig*
uush> Get-Thermal | Sort-Object -Property TempC -Descending
uush> Get-NetIPAddress | Where-Object { $_.Family -eq "IPv4" }
uush> Get-FileHash -Path build.zig -Algorithm BLAKE3
uush> Get-ChildItem -Path src | Export-Csv -Path /tmp/src.csv; Import-Csv -Path /tmp/src.csv | Measure-Object -Property SizeBytes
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
