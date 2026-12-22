# `uush` — UU-Shell

> *Like UU-Matter from IC2: universal, shapeless data that materializes into any object on your system.*

`uush` is a deterministic, self-describing, **object-based Linux shell** written in **Zig 0.17.1** (`zig-unchained`). It brings PowerShell's introspection model (`Verb-Noun`, `Get-Command`, `Get-Member`, `Get-Help`, `Get-Alias`, `Get-Module`, `Get-Verb`, `Get-CimInstance`, `Get-PSDrive`, `$PSVersionTable`, typed parameter binding, `$_.` & `Win32_*` reflection completion, and PowerShell syntax) natively to Linux using direct OS providers (`/proc`, `/sys`, `/sys/class/dmi`, `/sys/class/drm`, `statfs(2)`, `AF_NETLINK`, OpenRC/systemd, Portage/dpkg/pacman, and Flatpak) with seamless POSIX interop and mixed pipelines.

See [`SPEC.md`](./SPEC.md) for the full architecture and roadmap.

## Highlights (`v0.5.0` — 200 Reflected PowerShell Cmdlets)
- **200 reflected `Verb-Noun` cmdlets** across **16 provider modules** and **107 typed object schemas** (audited for zero name/alias collisions and 100% reflection coverage):
  1. **`Uush.Core` (15):** `Get-Command` (`-Module`/`-Verb`/`-Noun`/`-Name`), `Get-Member`, `Get-Help`, `Get-Process`, `Get-Location`, `Set-Location`, `Get-Env`, `Where-Object`, `Select-Object` (`-ExpandProperty`, `-Unique`, `-First`, `-Last`), `Sort-Object`, `Format-Table`, `Format-List`, `ConvertTo-Json`, `Clear-Host`, `Write-Warning`
  2. **`Uush.System` (7):** `Get-NetAdapter`, `Get-NetConnection`, `Get-Disk`, `Get-Mount` (`statfs(2)`), `Get-SystemInfo`, `Get-Service` (OpenRC & systemd), `Stop-Process` (`-Force`, `-WhatIf`, PID ≤ 1 guard)
  3. **`Uush.Filesystem` (11):** `Get-ChildItem` (recursive dir sizes, `-TotalSize`, `-Recurse`, `-Filter`, `-Force`, `-File`, `-Directory`, dirs-first sorted), `Get-Item`, `Get-Content` (`-Head`/`-Tail`), `Set-Content`, `Add-Content`, `Select-String`, `New-Item`, `Remove-Item` (safety guards), `Copy-Item`, `Move-Item`, `Test-Path`
  4. **`Uush.Language` (9):** `Get-Variable`, `Set-Variable`, `Remove-Variable`, `Write-Output`, `Measure-Object`, `Group-Object`, `ForEach-Object`, `ConvertFrom-Json`, `Tee-Object`
  5. **`Uush.Utility` (17):** `Get-Date`, `Get-Uptime`, `Get-Random`, `Start-Sleep`, `Get-FileHash` (SHA256/512/1/MD5/BLAKE3), `Get-Unique`, `Compare-Object`, `ConvertTo-Csv`/`ConvertFrom-Csv`, `Export-Csv`/`Import-Csv`, `ConvertTo-Html`, `Out-File`, `Out-Null`, `Out-String`, `Write-Host`, `New-Guid`
  6. **`Uush.Path` (13):** `Split-Path`, `Join-Path`, `Resolve-Path`, `Push-Location`/`Pop-Location`, `Clear-Content`, `Rename-Item`, `Get-ItemProperty`, `Set-ItemProperty` (`chmod`), `New-Symlink`, `Compress-Archive`/`Expand-Archive`, `Get-History`
  7. **`Uush.Admin` (14):** `Get-LocalUser`, `Get-LocalGroup`, `Get-NetRoute`, `Get-NetIPAddress` (`AF_NETLINK`), `Test-NetConnection`, `Resolve-DnsName`, `Invoke-WebRequest`, `Invoke-RestMethod`, `Get-Package` (Portage/dpkg/pacman + Flatpak system & user!), `Start-Service`/`Stop-Service`/`Restart-Service` (`-WhatIf`), `Get-Module`, `Get-Alias`
  8. **`Uush.Hardware` (14):** `Get-Host`, `Get-TimeZone`, `Start-Process`, `Wait-Process`, `Format-Hex`, `ConvertTo-Base64`/`ConvertFrom-Base64`, `Test-Json`, `Get-Clipboard`/`Set-Clipboard` (Wayland/X11), `Get-Battery`, `Get-Thermal` (`hwmon`), `Get-PciDevice`, `Get-UsbDevice`
  9. **`Uush.Cim` (12):** `Get-CimInstance` (`gcim`, `gwmi`, `Get-WmiObject` — 14 live CIM/WMI classes: `Win32_OperatingSystem`, `Win32_ComputerSystem`, `Win32_Processor`, `Win32_PhysicalMemory`, `Win32_BIOS`, `Win32_BaseBoard`, `Win32_VideoController`, `Win32_LogicalDisk`, `Win32_DiskDrive`, `Win32_NetworkAdapter`, `Win32_Service`, `Win32_Battery`, `Win32_UserAccount`, `Linux_KernelModule`), `Get-CimClass`, `Get-ComputerInfo`, `Get-Counter`, `Get-Culture`, `Get-UICulture`, `Get-KernelModule`, `Get-Sysctl`, `Get-CpuInfo`, `Get-MemoryInfo`, `Get-GpuInfo`, `Get-Display`
  10. **`Uush.PSCore` (14):** `Get-Verb`, `Get-PSDrive`, `Get-PSVersionTable`, `Get-ExecutionPolicy`, `Clear-History`, `Clear-Variable`, `Write-Verbose`, `Write-Debug`, `Write-Information`, `Write-Error`, `Read-Host`, `Format-Wide`, `Format-Custom`, `Get-Error`
  11. **`Uush.NetText` (14):** `Test-Connection`, `Get-NetNeighbor`, `Get-NetAdapterStatistics`, `Get-DnsClientServerAddress`, `Get-HostsEntry`, `ConvertFrom-StringData`, `ConvertTo-Xml`, `ConvertTo-Yaml`, `Join-String`, `Split-String`, `Format-Json`, `Get-Acl`, `Get-OpenFile`, `Get-CronJob`
  12. **`Uush.Desktop` (10):** `Get-Flatpak`, `Get-Container`, `Get-AudioDevice`, `Get-GitStatus`, `Get-GitLog`, `Get-GitBranch`, `Get-Port` (listening ports mapped to live PID & ProcessName!), `Get-LoginSession`, `Get-Font`, `Get-ShellBenchmark`
  13. **`Uush.Text` (14):** `Skip-Object`, `Get-Count`, `Reverse-Object`, `Format-Number`, `ConvertTo-Lower`/`Upper`, `Edit-String`, `Trim-String`, `Measure-String` (`wc`), `ConvertTo`/`From-UrlEncoded`, `Get-Hash`, `New-Password`, `ConvertFrom-Hex`
  14. **`Uush.Kernel` (14):** `Get-Partition`, `Get-Swap`, `Get-LoadAverage`, `Get-Cgroup`, `Get-Limit` (`ulimit`), `Get-ProcessTree` (`pstree`), `Get-Interrupt`, `Get-FileSystem`, `Get-KernelLog` (`dmesg`), `Get-Syslog`, `Get-Capabilities`, `Get-Namespace` (`lsns`), `Get-LoggedInUser`, `Get-BootInfo`
  15. **`Uush.Dev` (12):** `Get-EnvPath`, `Find-Executable` (`which`), `Get-GitDiff`, `Get-GitTag`, `Get-GitRemote`, native ELF header parser `Get-ElfInfo`, magic-byte `Get-MimeType` (`file`), `ConvertFrom-Ini`, `ConvertFrom-Toml`, BLAKE3 `Find-DuplicateFile`, `Get-LineCount` (`loc`), `Test-Port`
  16. **`Uush.PSCompat` (10):** `New-Object`, `Add-Member`, `Select-Expand`, `Get-Range` (`seq`), `Get-Timestamp`, `Convert-Size`, `Get-Calendar` (`cal`), `Get-Tree` (`tree`), `Get-Diff`, `Get-ShellStats`
- **Terminal-aware rendering:** `TIOCGWINSZ` auto-fitting with `…` truncation, right-aligned numbers/sizes, zero trailing-space wrapping, and clean line-by-line scalar output.
- **Session variables, chaining & mixed pipelines:** `$procs = Get-Process`, `$lim = 100MB`, `$PSVersionTable`, `$env:PATH`, `$?`, `$LASTEXITCODE`, `;`, `>` / `>>`, `ip -j addr | ConvertFrom-Json`, and smart POSIX short-alias fallback (`ls -la`, `uname -sr`, `git status`, `!cmd`).
- **Interactive UX:** Raw-mode prompt protection, live UU-Matter syntax highlighting, persistent `~/.uush_history` + `Ctrl+R`, and context-aware Tab completion (all 200 cmdlets, `-Params`, `$_.Properties`, `Win32_*` CIM classes, `Get-Help` targets, `$env:`, nested paths, and `$PATH` binaries).

## Example Session

```powershell
uush> Get-Module
uush> Get-CimInstance Win32_BIOS
uush> Get-Package *vesktop*
uush> Get-Port | Sort-Object -Property Port
uush> Get-LineCount -Path src
uush> Get-ElfInfo zig-out/bin/uush | Format-List
uush> Get-Range 1 10 | ForEach-Object { $_ * $_ } | Join-String -Separator ", "
uush> Get-Command -Module Uush.Cim | Format-Wide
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
