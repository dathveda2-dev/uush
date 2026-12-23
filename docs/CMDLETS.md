# uush Cmdlet Reference (v0.6.0)

**207 cmdlets** across **17 modules** with **261 built-in aliases**.

> Auto-generated from the live `uush` Reflection Registry (`Get-Module`, `Get-Command`, `Get-Help`) via `python3 scripts/gen-docs.py`. Do not edit by hand; run `python3 scripts/gen-docs.py --check` to verify sync.

## Modules

| Module | Cmdlets | Aliases |
| --- | ---: | ---: |
| [Uush.Core](#uushcore) | 15 | 20 |
| [Uush.System](#uushsystem) | 7 | 13 |
| [Uush.Filesystem](#uushfilesystem) | 11 | 23 |
| [Uush.Language](#uushlanguage) | 9 | 11 |
| [Uush.Utility](#uushutility) | 17 | 19 |
| [Uush.Path](#uushpath) | 13 | 16 |
| [Uush.Admin](#uushadmin) | 14 | 17 |
| [Uush.Hardware](#uushhardware) | 14 | 15 |
| [Uush.LinuxHw](#uushlinuxhw) | 10 | 14 |
| [Uush.Shell](#uushshell) | 12 | 13 |
| [Uush.NetText](#uushnettext) | 14 | 17 |
| [Uush.Desktop](#uushdesktop) | 10 | 11 |
| [Uush.Text](#uushtext) | 14 | 15 |
| [Uush.Kernel](#uushkernel) | 14 | 18 |
| [Uush.Dev](#uushdev) | 12 | 15 |
| [Uush.Object](#uushobject) | 10 | 11 |
| [Uush.Ricing](#uushricing) | 11 | 13 |

## Uush.Core

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `Get-Command` | `gcm` | -Name &lt;String&gt;, -Verb &lt;String&gt;, -Noun &lt;String&gt;, -Module &lt;String&gt; | `cmdlet` | Lists registered uush cmdlets, aliases, and verbs. |
| `Get-Member` | `gm` | — | `type_member` | Inspects reflected properties and methods of pipeline objects. |
| `Get-Help` | `help` | -Name &lt;String&gt; | `cmdlet` | Displays parameter sets, aliases, and examples for a cmdlet. |
| `Get-Process` | `ps`, `gps` | -Name &lt;String&gt;, -Id &lt;Int64&gt; | `process` | Lists live Linux processes directly from /proc. |
| `Get-Location` | `pwd`, `gl` | — | `location` | Gets the current working directory. |
| `Set-Location` | `cd`, `sl` | -Path &lt;String&gt; | `location` | Changes the current working directory. |
| `Get-Env` | `env` | -Name &lt;String&gt; | `env_var` | Lists environment variables as typed EnvVar objects. |
| `Where-Object` | `where`, `?` | -FilterScript &lt;ScriptBlock&gt; | `any` | Filters pipeline objects using a typed predicate block. |
| `Select-Object` | `select` | -Property &lt;String[]&gt;, -ExpandProperty &lt;String&gt;, -First &lt;Int64&gt;, -Last &lt;Int64&gt;, -Unique &lt;Switch&gt; | `any` | Projects properties, deduplicates (-Unique), or slices the first/last N objects. |
| `Sort-Object` | `sort` | -Property &lt;String&gt;, -Descending &lt;Switch&gt;, -Unique &lt;Switch&gt; | `any` | Sorts pipeline objects by a typed property. |
| `Format-Table` | `ft` | — | `any` | Formats output as a columnar table. |
| `Format-List` | `fl` | — | `any` | Formats output as a key/value property list. |
| `ConvertTo-Json` | `json` | — | `string` | Serializes pipeline objects to JSON. |
| `Clear-Host` | `clear`, `cls` | — | `null_val` | Clears the terminal screen. |
| `Write-Warning` | `warn` | -Message &lt;String&gt; | `null_val` | Writes a structured WARNING diagnostic message to stderr without polluting the pipeline. |

<details>
<summary>Uush.Core Examples (15)</summary>

```sh
# Get-Command
Get-Command -Verb Get
# Get-Member
Get-Process | Get-Member
# Get-Help
Get-Help Get-Process
# Get-Process
Get-Process | Where-Object { $_.MemoryBytes -gt 100MB } | Sort-Object -Property MemoryBytes -Descending
# Get-Location
Get-Location
# Set-Location
Set-Location /tmp
# Get-Env
Get-Env -Name *PATH*
# Where-Object
Get-Process | Where-Object { $_.Name -like '*zig*' }
# Select-Object
Get-Process | Select-Object -First 5 -Property Pid, Name, MemoryBytes
# Sort-Object
Get-Process | Sort-Object -Property MemoryBytes -Descending
# Format-Table
Get-Process | Format-Table
# Format-List
Get-Process -Id 1 | Format-List
# ConvertTo-Json
Get-Location | ConvertTo-Json
# Clear-Host
Clear-Host
# Write-Warning
Write-Warning 'Low disk space'
```

</details>

## Uush.System

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `Get-NetAdapter` | `gna`, `ip` | -Name &lt;String&gt; | `net_adapter` | Lists network interfaces and counters directly from /sys/class/net. |
| `Get-NetConnection` | `gnc`, `ss` | -State &lt;String&gt;, -LocalPort &lt;UInt64&gt;, -Protocol &lt;String&gt; | `net_connection` | Lists active TCP/UDP sockets parsed directly from /proc/net. |
| `Get-Disk` | `gdisk`, `lsblk` | -Name &lt;String&gt; | `disk` | Lists block devices and geometry directly from /sys/block. |
| `Get-Mount` | `gmount`, `df` | -Name &lt;String&gt;, -FsType &lt;String&gt;, -All &lt;Switch&gt; | `mount` | Lists mounted filesystems from /proc/mounts with live statfs(2) usage. |
| `Get-SystemInfo` | `sysinfo`, `uname` | — | `system_info` | Reports kernel, OS, CPU, memory, and uptime directly from /proc and /etc/os-release. |
| `Get-Service` | `gsv` | -Name &lt;String&gt;, -Status &lt;String&gt; | `service` | Enumerates OpenRC or systemd services and their status/runlevel. |
| `Stop-Process` | `spps`, `kill` | -Id &lt;Int64&gt;, -Force &lt;Switch&gt;, -WhatIf &lt;Switch&gt; | `stop_process_result` | Sends SIGTERM (or SIGKILL with -Force) to PIDs or piped Linux.Process objects. |

<details>
<summary>Uush.System Examples (7)</summary>

```sh
# Get-NetAdapter
Get-NetAdapter -Name w*
# Get-NetConnection
Get-NetConnection -State LISTEN
# Get-Disk
Get-Disk -Name nvme*
# Get-Mount
Get-Mount -FsType ext4
# Get-SystemInfo
Get-SystemInfo | Format-List
# Get-Service
Get-Service -Status Running
# Stop-Process
Get-Process -Name sleep | Stop-Process -WhatIf
```

</details>

## Uush.Filesystem

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `Get-ChildItem` | `ls`, `dir`, `gci` | -Path &lt;String&gt;, -Filter &lt;String&gt;, -Recurse &lt;Switch&gt;, -Force &lt;Switch&gt;, -File &lt;Switch&gt;, -Directory &lt;Switch&gt;, -TotalSize &lt;Switch&gt; | `file_item` | Lists items in a directory as typed FileItem objects. |
| `Get-Item` | `gi`, `stat` | -Path &lt;String&gt;, -TotalSize &lt;Switch&gt; | `file_item` | Gets metadata (including POSIX permissions) for a single file or directory. |
| `Get-Content` | `gc`, `cat`, `type` | -Path &lt;String&gt;, -TotalCount &lt;Int64&gt;, -Head &lt;Int64&gt;, -Tail &lt;Int64&gt; | `text_line` | Reads text file content line-by-line as typed TextLine objects. |
| `Set-Content` | `sc` | -Path &lt;String&gt;, -Value &lt;String&gt; | `null_val` | Writes -Value or piped input lines to a file, creating or truncating it. |
| `Add-Content` | `ac` | -Path &lt;String&gt;, -Value &lt;String&gt; | `null_val` | Appends -Value or piped input lines to a file, creating it if absent. |
| `Select-String` | `sls`, `grep` | -Pattern &lt;String&gt;, -Path &lt;String&gt;, -CaseSensitive &lt;Switch&gt;, -NotMatch &lt;Switch&gt; | `match_info` | Searches lines from files or pipeline objects for a substring or wildcard pattern. |
| `New-Item` | `ni`, `touch`, `mkdir` | -Path &lt;String&gt;, -ItemType &lt;String&gt;, -Force &lt;Switch&gt; | `file_item` | Creates a new file or directory (with optional nested parent creation). |
| `Remove-Item` | `ri`, `rm`, `del` | -Path &lt;String&gt;, -Recurse &lt;Switch&gt;, -Force &lt;Switch&gt; | `null_val` | Removes a file or directory with safety guards against dangerous paths. |
| `Copy-Item` | `cpi`, `cp` | -Path &lt;String&gt;, -Destination &lt;String&gt;, -Recurse &lt;Switch&gt;, -Force &lt;Switch&gt; | `file_item` | Copies a file or directory to a destination path. |
| `Move-Item` | `mi`, `mv` | -Path &lt;String&gt;, -Destination &lt;String&gt;, -Force &lt;Switch&gt; | `file_item` | Moves or renames a file or directory to a destination path. |
| `Test-Path` | `tp` | -Path &lt;String&gt;, -PathType &lt;String&gt; | `bool_val` | Tests whether a path exists and optionally checks if it is a File or Container. |

<details>
<summary>Uush.Filesystem Examples (11)</summary>

```sh
# Get-ChildItem
Get-ChildItem -Path src -Filter *.zig -Recurse
# Get-Item
Get-Item -Path build.zig | Format-List
# Get-Content
Get-Content -Path src/main.zig -Head 20
# Set-Content
Set-Content -Path notes.txt -Value 'hello uush'
# Add-Content
Add-Content -Path notes.txt -Value 'another line'
# Select-String
Get-ChildItem -Filter *.zig | Select-String -Pattern 'pub fn'
# New-Item
New-Item -Path a/b/c -ItemType Directory -Force
# Remove-Item
Remove-Item -Path ./build-tmp -Recurse
# Copy-Item
Copy-Item -Path a.txt -Destination b.txt
# Move-Item
Move-Item -Path old.txt -Destination new.txt
# Test-Path
Test-Path -Path src -PathType Container
```

</details>

## Uush.Language

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `Get-Variable` | `gv` | -Name &lt;String&gt; | `variable` | Lists session variables stored in the current uush session. |
| `Set-Variable` | `sv` | -Name &lt;String&gt;, -Value &lt;Object&gt; | `null_val` | Sets a session variable to one or more typed values. |
| `Remove-Variable` | `rv` | -Name &lt;String&gt; | `null_val` | Removes a session variable from the current uush session. |
| `Write-Output` | `echo`, `write` | -InputObject &lt;Object[]&gt; | `any` | Emits typed positional values directly into the pipeline. |
| `Measure-Object` | `measure` | -Property &lt;String&gt; | `measure_info` | Computes Count, Sum, Average, Minimum, and Maximum across pipeline objects. |
| `Group-Object` | `group` | -Property &lt;String&gt; | `group_info` | Groups pipeline objects by a property and sorts groups by count descending. |
| `ForEach-Object` | `foreach`, `%` | -Process &lt;ScriptBlock&gt; | `any` | Evaluates a projection or arithmetic script block for each pipeline item. |
| `ConvertFrom-Json` | `from-json` | -InputObject &lt;String&gt; | `custom` | Parses JSON text into native typed uush pipeline objects. |
| `Tee-Object` | `tee` | -Variable &lt;String&gt;, -FilePath &lt;String&gt; | `any` | Passes pipeline objects unchanged while saving them to a variable or file. |

<details>
<summary>Uush.Language Examples (9)</summary>

```sh
# Get-Variable
Get-Variable -Name *foo*
# Set-Variable
Set-Variable -Name limit -Value 512MB
# Remove-Variable
Remove-Variable -Name limit
# Write-Output
Write-Output 10 20 30 | Measure-Object
# Measure-Object
Get-Process | Measure-Object -Property MemoryBytes
# Group-Object
Get-ChildItem | Group-Object -Property Kind
# ForEach-Object
Get-ChildItem | ForEach-Object { $_.SizeBytes / 1024 }
# ConvertFrom-Json
ConvertFrom-Json '{"name":"uush","ok":true}'
# Tee-Object
Get-Process | Tee-Object -Variable procs | Select-Object -First 5
```

</details>

## Uush.Utility

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `Get-Date` | `date` | -Format &lt;String&gt; | `date_time` | Gets the current UTC date and time as a Linux.DateTime object or formatted string. |
| `Get-Uptime` | `uptime` | — | `uptime` | Reads system uptime from /proc/uptime as a Linux.Uptime object. |
| `Get-Random` | `rand` | -Minimum &lt;Int64&gt;, -Maximum &lt;Int64&gt;, -Count &lt;Int64&gt; | `int_val` | Generates cryptographically random numbers or selects random items from the pipeline. |
| `Start-Sleep` | `sleep` | -Seconds &lt;Float64&gt;, -Milliseconds &lt;Float64&gt; | `null_val` | Suspends execution for the specified duration via nanosleep(2). |
| `Get-FileHash` | `hash`, `sha256sum` | -Path &lt;String&gt;, -Algorithm &lt;String&gt; | `file_hash` | Computes the cryptographic hash of files using SHA256, SHA512, SHA1, MD5, or BLAKE3. |
| `Get-Unique` | `gu` | -CaseSensitive &lt;Switch&gt; | `any` | Removes duplicate items from pipeline input while preserving first-seen order. |
| `Compare-Object` | `diff`, `compare` | -ReferencePath &lt;String&gt;, -DifferencePath &lt;String&gt;, -ReferenceObject &lt;String&gt;, -DifferenceObject &lt;String&gt;, -IncludeEqual &lt;Switch&gt;, -ExcludeDifferent &lt;Switch&gt; | `compare_result` | Compares two files line-by-line or two comma-separated lists and emits differences. |
| `ConvertTo-Csv` | `to-csv` | -Delimiter &lt;String&gt; | `string` | Serializes pipeline objects into RFC-4180 CSV text. |
| `ConvertFrom-Csv` | `from-csv` | -InputObject &lt;String&gt;, -Delimiter &lt;String&gt; | `object` | Parses RFC-4180 CSV text into typed objects. |
| `Export-Csv` | `epcsv` | -Path &lt;String&gt;, -Delimiter &lt;String&gt; | `null_val` | Exports pipeline objects as an RFC-4180 CSV file. |
| `Import-Csv` | `ipcsv` | -Path &lt;String&gt;, -Delimiter &lt;String&gt; | `object` | Imports an RFC-4180 CSV file as typed pipeline objects. |
| `ConvertTo-Html` | `to-html` | — | `string` | Renders pipeline objects as an escaped HTML table string. |
| `Out-File` | `of` | -FilePath &lt;String&gt;, -Append &lt;Switch&gt; | `null_val` | Renders pipeline output as monochrome text and writes it to a file. |
| `Out-Null` | `onull` | — | `null_val` | Discards all pipeline input and emits nothing. |
| `Out-String` | `ostr` | — | `string` | Renders pipeline objects into a single monochrome string value. |
| `Write-Host` | `wh` | -Object &lt;String&gt;, -ForegroundColor &lt;String&gt;, -NoNewline &lt;Switch&gt; | `null_val` | Writes colored text directly to stdout without polluting the pipeline. |
| `New-Guid` | `guid` | — | `string` | Generates a cryptographically random RFC-4122 UUIDv4 string. |

<details>
<summary>Uush.Utility Examples (17)</summary>

```sh
# Get-Date
Get-Date -Format 'yyyy-MM-dd'
# Get-Uptime
Get-Uptime
# Get-Random
Get-Random -Minimum 1 -Maximum 100 -Count 5
# Start-Sleep
Start-Sleep -Milliseconds 250
# Get-FileHash
Get-FileHash -Path build.zig -Algorithm BLAKE3
# Get-Unique
Get-Content list.txt | Get-Unique -CaseSensitive
# Compare-Object
Compare-Object -ReferencePath a.txt -DifferencePath b.txt -IncludeEqual
# ConvertTo-Csv
Get-Process | Select-Object Name,Pid | ConvertTo-Csv
# ConvertFrom-Csv
Get-Content data.csv | ConvertFrom-Csv
# Export-Csv
Get-ChildItem | Export-Csv -Path files.csv
# Import-Csv
Import-Csv -Path files.csv
# ConvertTo-Html
Get-ChildItem | ConvertTo-Html | Out-File index.html
# Out-File
Get-Process | Out-File -FilePath procs.txt -Append
# Out-Null
Get-ChildItem | Out-Null
# Out-String
Get-Uptime | Out-String
# Write-Host
Write-Host 'Build OK' -ForegroundColor Green
# New-Guid
New-Guid
```

</details>

## Uush.Path

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `Split-Path` | `sp` | -Path &lt;String&gt;, -Parent &lt;Switch&gt;, -Leaf &lt;Switch&gt;, -LeafBase &lt;Switch&gt;, -Extension &lt;Switch&gt;, -IsAbsolute &lt;Switch&gt; | `any` | Returns the specified part of a path (parent, leaf, base name, extension, or absolute check). |
| `Join-Path` | `jp` | -Path &lt;String&gt;, -ChildPath &lt;String&gt; | `string` | Combines a base path and child path with normalized POSIX slashes. |
| `Resolve-Path` | `rvpa`, `realpath` | -Path &lt;String&gt; | `string` | Resolves the canonical absolute path of a file or directory. |
| `Push-Location` | `pushd` | -Path &lt;String&gt; | `location` | Saves the current directory on the location stack and changes to -Path. |
| `Pop-Location` | `popd` | — | `location` | Restores the most recently pushed directory from the location stack. |
| `Clear-Content` | `clc` | -Path &lt;String&gt; | `null_val` | Truncates file contents to zero bytes without deleting the file. |
| `Rename-Item` | `rni`, `ren` | -Path &lt;String&gt;, -NewName &lt;String&gt; | `file_item` | Renames a file or directory within its current parent directory. |
| `Get-ItemProperty` | `gp` | -Path &lt;String&gt; | `file_item` | Gets detailed POSIX stat metadata (inode, hard links, permissions, mtime) for a path. |
| `Set-ItemProperty` | `chmod` | -Path &lt;String&gt;, -Mode &lt;String&gt; | `file_item` | Updates POSIX octal permission bits on a file or directory via fchmodat. |
| `New-Symlink` | `ln` | -Path &lt;String&gt;, -Target &lt;String&gt; | `file_item` | Creates a symbolic link at -Path pointing to -Target. |
| `Compress-Archive` | `zip` | -Path &lt;String&gt;, -DestinationPath &lt;String&gt; | `archive_result` | Creates a .tar.gz, .tgz, .tar, or .zip archive using tar/zip without shell invocation. |
| `Expand-Archive` | `unzip` | -Path &lt;String&gt;, -DestinationPath &lt;String&gt; | `archive_result` | Extracts a .tar.gz, .tgz, .tar, or .zip archive using tar/unzip without shell invocation. |
| `Get-History` | `h`, `history` | -Count &lt;Int64&gt; | `history_entry` | Reads persistent command history from ~/.uush_history as typed objects. |

<details>
<summary>Uush.Path Examples (13)</summary>

```sh
# Split-Path
Split-Path -Path /etc/nginx/nginx.conf -LeafBase
# Join-Path
Join-Path -Path src -ChildPath main.zig
# Resolve-Path
Resolve-Path ./src/../build.zig
# Push-Location
Push-Location /tmp
# Pop-Location
Pop-Location
# Clear-Content
Clear-Content -Path debug.log
# Rename-Item
Rename-Item -Path old.txt -NewName new.txt
# Get-ItemProperty
Get-ItemProperty -Path build.zig | Format-List
# Set-ItemProperty
Set-ItemProperty -Path run.sh -Mode 0755
# New-Symlink
New-Symlink -Path latest -Target v1.0
# Compress-Archive
Compress-Archive -Path src -DestinationPath src.tar.gz
# Expand-Archive
Expand-Archive -Path src.tar.gz -DestinationPath out
# Get-History
Get-History -Count 20
```

</details>

## Uush.Admin

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `Get-LocalUser` | `glu` | -Name &lt;String&gt; | `local_user` | Lists local user accounts parsed directly from /etc/passwd. |
| `Get-LocalGroup` | `glg` | -Name &lt;String&gt; | `local_group` | Lists local groups parsed directly from /etc/group. |
| `Get-NetRoute` | `gnr`, `route` | -InterfaceAlias &lt;String&gt; | `net_route` | Lists IPv4 kernel routing table entries from /proc/net/route. |
| `Get-NetIPAddress` | `gnip` | -InterfaceAlias &lt;String&gt;, -Name &lt;String&gt;, -AddressFamily &lt;String&gt; | `net_ip_address` | Lists interface IPv4/IPv6 addresses via AF_NETLINK RTM_GETADDR. |
| `Test-NetConnection` | `tnc` | -ComputerName &lt;String&gt;, -Port &lt;UInt64&gt;, -TimeoutMs &lt;UInt64&gt; | `net_test_result` | Tests TCP connectivity with a non-blocking socket connect and poll timeout. |
| `Resolve-DnsName` | `rdns`, `nslookup` | -Name &lt;String&gt; | `dns_record` | Resolves a hostname via /etc/hosts, std.Io.net, or getent fallback. |
| `Invoke-WebRequest` | `iwr`, `curl` | -Uri &lt;String&gt;, -Method &lt;String&gt;, -TimeoutSec &lt;UInt64&gt; | `web_response` | Fetches an HTTP/HTTPS URI using curl argv (no shell injection). |
| `Invoke-RestMethod` | `irm` | -Uri &lt;String&gt;, -Method &lt;String&gt;, -TimeoutSec &lt;UInt64&gt; | `custom` | Fetches a REST endpoint and auto-parses JSON responses into native objects. |
| `Get-Package` | `gpkg` | -Name &lt;String&gt; | `package` | Reads installed packages directly from Portage, dpkg, or pacman DB. |
| `Start-Service` | `sasv` | -Name &lt;String&gt;, -WhatIf &lt;Switch&gt; | `service_action` | Starts an OpenRC or systemd service (supports -WhatIf). |
| `Stop-Service` | `spsv` | -Name &lt;String&gt;, -WhatIf &lt;Switch&gt; | `service_action` | Stops an OpenRC or systemd service (supports -WhatIf). |
| `Restart-Service` | `rsv` | -Name &lt;String&gt;, -WhatIf &lt;Switch&gt; | `service_action` | Restarts an OpenRC or systemd service (supports -WhatIf). |
| `Get-Module` | `gmo` | -Name &lt;String&gt; | `module_info` | Lists loaded uush cmdlet modules and cmdlet/alias counts. |
| `Get-Alias` | `gal` | -Name &lt;String&gt; | `alias_info` | Lists every registered cmdlet alias and its canonical definition. |

<details>
<summary>Uush.Admin Examples (14)</summary>

```sh
# Get-LocalUser
Get-LocalUser -Name root
# Get-LocalGroup
Get-LocalGroup -Name wheel
# Get-NetRoute
Get-NetRoute
# Get-NetIPAddress
Get-NetIPAddress -InterfaceAlias lo
# Test-NetConnection
Test-NetConnection 127.0.0.1 22
# Resolve-DnsName
Resolve-DnsName localhost
# Invoke-WebRequest
Invoke-WebRequest https://example.com
# Invoke-RestMethod
Invoke-RestMethod https://api.github.com/repos/dathveda2-dev/uush
# Get-Package
Get-Package -Name *zig*
# Start-Service
Start-Service sshd -WhatIf
# Stop-Service
Stop-Service sshd -WhatIf
# Restart-Service
Restart-Service sshd -WhatIf
# Get-Module
Get-Module
# Get-Alias
Get-Alias -Name g*
```

</details>

## Uush.Hardware

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `Get-Host` | `ghost` | — | `host_info` | Returns UU-Shell host version, Zig version, terminal width, and PID. |
| `Get-TimeZone` | `tz` | — | `time_zone` | Reports the system timezone from /etc/timezone or /etc/localtime and LANG locale. |
| `Start-Process` | `saps`, `start` | -FilePath &lt;String&gt;, -ArgumentList &lt;String[]&gt;, -Wait &lt;Switch&gt; | `started_process` | Spawns a process with optional arguments and -Wait flag. |
| `Wait-Process` | `wait` | -Id &lt;Int64&gt;, -Timeout &lt;Float64&gt; | `started_process` | Polls /proc/&lt;pid&gt; until target PIDs exit or -Timeout seconds elapse. |
| `Format-Hex` | `fhx` | -Path &lt;String&gt;, -InputObject &lt;String&gt;, -Count &lt;UInt64&gt; | `hex_line` | Produces a 16-byte-per-row hexadecimal dump of a file, string, or piped input. |
| `ConvertTo-Base64` | `b64` | -InputObject &lt;String&gt; | `string` | Encodes a string or piped values using standard Base64. |
| `ConvertFrom-Base64` | `unb64` | -InputObject &lt;String&gt; | `string` | Decodes standard Base64 text or piped values. |
| `Test-Json` | `tjson` | -Json &lt;String&gt; | `bool_val` | Validates whether a string or piped text is syntactically valid JSON. |
| `Get-Clipboard` | `gcb` | — | `string` | Reads clipboard text via wl-paste (Wayland) or xclip (X11). |
| `Set-Clipboard` | `scb` | -Value &lt;String&gt; | `null_val` | Copies text or piped values to clipboard via wl-copy (Wayland) or xclip (X11). |
| `Get-Battery` | `gbat` | -All &lt;Switch&gt; | `battery` | Lists battery power supplies directly from /sys/class/power_supply. |
| `Get-Thermal` | `gtemp` | -Name &lt;String&gt; | `thermal_sensor` | Reads temperature sensors directly from /sys/class/hwmon/hwmon*/temp*_input. |
| `Get-PciDevice` | `lspci` | -Name &lt;String&gt;, -Driver &lt;String&gt; | `pci_device` | Lists PCI devices directly from /sys/bus/pci/devices. |
| `Get-UsbDevice` | `lsusb` | -Name &lt;String&gt; | `usb_device` | Lists USB devices directly from /sys/bus/usb/devices. |

<details>
<summary>Uush.Hardware Examples (14)</summary>

```sh
# Get-Host
Get-Host | Format-List
# Get-TimeZone
Get-TimeZone
# Start-Process
Start-Process -FilePath /bin/true -Wait
# Wait-Process
Wait-Process -Id 12345 -Timeout 10
# Format-Hex
Format-Hex -InputObject "hello uush"
# ConvertTo-Base64
ConvertTo-Base64 "hello uush"
# ConvertFrom-Base64
ConvertFrom-Base64 "aGVsbG8gdXVzaA=="
# Test-Json
Test-Json '{"ok":true}'
# Get-Clipboard
Get-Clipboard
# Set-Clipboard
Set-Clipboard "copied from uush"
# Get-Battery
Get-Battery
# Get-Thermal
Get-Thermal -Name *cpu*
# Get-PciDevice
Get-PciDevice -Driver amdgpu
# Get-UsbDevice
Get-UsbDevice -Name *mouse*
```

</details>

## Uush.LinuxHw

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `Get-HardwareInfo` | `hwinfo`, `compinfo` | — | `computer_info` | Collects DMI firmware, OS, kernel, CPU, memory, and uptime info. |
| `Get-Counter` | `gcnt` | -Counter &lt;String&gt; | `perf_counter` | Reads live CPU load, memory, swap, and kernel counters from /proc. |
| `Get-Culture` | `gcult` | — | `culture_info` | Parses active locale settings from LC_ALL, LANG, LC_CTYPE, LC_TIME, and LC_NUMERIC. |
| `Get-UICulture` | `guicult` | — | `culture_info` | Parses UI message locale settings from LANGUAGE, LC_MESSAGES, and LANG. |
| `Get-KernelModule` | `lsmod`, `gkmod` | -Name &lt;String&gt; | `kernel_module` | Lists loaded Linux kernel modules directly from /proc/modules. |
| `Get-Sysctl` | `gsysctl` | -Name &lt;String&gt; | `sysctl_param` | Reads kernel parameters from /proc/sys using dotted sysctl names or wildcards. |
| `Get-CpuInfo` | `lscpu`, `gcpu` | — | `cpu_info` | Reports CPU model, vendor, cores, clock speed, cache size, and AVX2/AES flags. |
| `Get-MemoryInfo` | `free`, `gmem` | — | `memory_info` | Reports physical RAM, page cache, and swap usage from /proc/meminfo. |
| `Get-GpuInfo` | `ggpu` | — | `gpu_info` | Inspects DRM GPU devices, drivers, PCI IDs, VRAM, and busy percentage. |
| `Get-Display` | `gdisp` | — | `display_info` | Lists DRM display connectors, connection status, enabled state, and mode. |

<details>
<summary>Uush.LinuxHw Examples (10)</summary>

```sh
# Get-HardwareInfo
Get-HardwareInfo | Format-List
# Get-Counter
Get-Counter mem/*
# Get-Culture
Get-Culture
# Get-UICulture
Get-UICulture
# Get-KernelModule
Get-KernelModule -Name amd*
# Get-Sysctl
Get-Sysctl vm.*
# Get-CpuInfo
Get-CpuInfo | Format-List
# Get-MemoryInfo
Get-MemoryInfo
# Get-GpuInfo
Get-GpuInfo
# Get-Display
Get-Display
```

</details>

## Uush.Shell

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `Get-Verb` | `gverb` | -Verb &lt;String&gt; | `verb_info` | Lists approved uush verbs, groups, and registered cmdlet counts. |
| `Get-Version` | `ver`, `uushver` | — | `ps_version` | Displays uush version, Zig version, platform, architecture, and cmdlet counts. |
| `Clear-History` | `clhy` | — | `null_val` | Truncates the persistent ~/.uush_history file. |
| `Clear-Variable` | `clv` | -Name &lt;String&gt; | `null_val` | Clears the value of a session variable while keeping it registered. |
| `Write-Verbose` | `wv` | -Message &lt;String&gt; | `null_val` | Writes a verbose diagnostic message to stderr. |
| `Write-Debug` | `wd` | -Message &lt;String&gt; | `null_val` | Writes a debug diagnostic message to stderr. |
| `Write-Information` | `wi` | -MessageData &lt;String&gt; | `null_val` | Writes an informational message to stdout. |
| `Write-Error` | `we` | -Message &lt;String&gt; | `null_val` | Writes an error message to stderr and returns a non-zero exit status. |
| `Read-Host` | `rh` | -Prompt &lt;String&gt; | `string` | Prompts the user and reads a single line from stdin into the pipeline. |
| `Format-Wide` | `fw` | -Property &lt;String&gt;, -Column &lt;UInt64&gt; | `string` | Formats pipeline objects into a compact multi-column grid. |
| `Format-Custom` | `fc` | — | `string` | Formats pipeline objects as an indented typed class/tree view. |
| `Get-Error` | `gerr` | — | `custom` | Reports the last command exit code as a structured Uush.ErrorRecord. |

<details>
<summary>Uush.Shell Examples (12)</summary>

```sh
# Get-Verb
Get-Verb -Verb G*
# Get-Version
Get-Version | Format-List
# Clear-History
Clear-History
# Clear-Variable
Clear-Variable -Name items
# Write-Verbose
Write-Verbose "Loading modules"
# Write-Debug
Write-Debug "Cache miss"
# Write-Information
Write-Information "Build completed"
# Write-Error
Write-Error "Operation failed"
# Read-Host
$name = Read-Host -Prompt "Name"
# Format-Wide
Get-ChildItem | Format-Wide -Column 4
# Format-Custom
Get-Process | Select-Object -First 2 | Format-Custom
# Get-Error
Get-Error
```

</details>

## Uush.NetText

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `Test-Connection` | `ping`, `tc` | -ComputerName &lt;String&gt;, -Count &lt;UInt64&gt;, -TimeoutSec &lt;UInt64&gt; | `ping_result` | Sends ICMP echo requests via ping(1) and returns structured latency results. |
| `Get-NetNeighbor` | `gnn`, `arp` | -Interface &lt;String&gt;, -IPAddress &lt;String&gt; | `net_neighbor` | Lists ARP neighbor cache entries parsed directly from /proc/net/arp. |
| `Get-NetAdapterStatistics` | `gnas` | -Name &lt;String&gt; | `net_adapter_stats` | Reads interface RX/TX byte, packet, and error counters from /sys/class/net. |
| `Get-DnsClientServerAddress` | `gdns` | — | `dns_server` | Parses configured DNS nameservers and search domain from /etc/resolv.conf. |
| `Get-HostsEntry` | `ghosts` | — | `hosts_entry` | Parses static host mappings from /etc/hosts. |
| `ConvertFrom-StringData` | `from-kv` | -StringData &lt;String&gt; | `key_value` | Parses KEY=VALUE lines (skipping comments and stripping quotes) into key/value objects. |
| `ConvertTo-Xml` | `to-xml` | — | `string` | Serializes pipeline objects into well-formed UTF-8 XML with entity escaping. |
| `ConvertTo-Yaml` | `to-yaml` | — | `string` | Serializes pipeline objects into clean YAML list/mapping text. |
| `Join-String` | `jstr` | -Separator &lt;String&gt;, -Property &lt;String&gt;, -OutputPrefix &lt;String&gt;, -OutputSuffix &lt;String&gt;, -SingleQuote &lt;Switch&gt;, -DoubleQuote &lt;Switch&gt; | `string` | Joins pipeline items or a selected property into one formatted string. |
| `Split-String` | `sstr` | -Delimiter &lt;String&gt;, -InputObject &lt;String&gt; | `string` | Splits input strings on a delimiter (or whitespace by default) into pipeline items. |
| `Format-Json` | `pjson` | — | `string` | Pretty-prints pipeline objects or JSON strings as 2-space indented JSON. |
| `Get-Acl` | `gacl` | -Path &lt;String&gt; | `acl_info` | Reads file ownership and POSIX permission bits via statx(2). |
| `Get-OpenFile` | `lsof`, `gof` | -Id &lt;Int64&gt; | `open_file` | Lists open file descriptor symlink targets from /proc/&lt;pid&gt;/fd/*. |
| `Get-CronJob` | `gcron` | — | `cron_job` | Parses scheduled cron jobs from /etc/crontab and /etc/cron.d/*. |

<details>
<summary>Uush.NetText Examples (14)</summary>

```sh
# Test-Connection
Test-Connection 1.1.1.1 -Count 4
# Get-NetNeighbor
Get-NetNeighbor
# Get-NetAdapterStatistics
Get-NetAdapterStatistics -Name lo
# Get-DnsClientServerAddress
Get-DnsClientServerAddress
# Get-HostsEntry
Get-HostsEntry
# ConvertFrom-StringData
ConvertFrom-StringData 'HOST="localhost"'
# ConvertTo-Xml
Get-HostsEntry | ConvertTo-Xml
# ConvertTo-Yaml
Get-HostsEntry | ConvertTo-Yaml
# Join-String
Get-HostsEntry | Join-String -Property IPAddress -Separator ', ' -DoubleQuote -OutputPrefix '[' -OutputSuffix ']'
# Split-String
Split-String -InputObject 'a,b,c' -Delimiter ','
# Format-Json
Get-HostsEntry | Format-Json
# Get-Acl
Get-Acl /etc/hosts
# Get-OpenFile
Get-OpenFile -Id 1
# Get-CronJob
Get-CronJob
```

</details>

## Uush.Desktop

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `Get-Flatpak` | `gfp` | -Name &lt;String&gt; | `flatpak_app` | Lists installed system and user Flatpak apps directly from disk without subprocesses. |
| `Get-Container` | `gcont` | -Name &lt;String&gt;, -State &lt;String&gt; | `container_info` | Lists containers from podman or docker if installed and running. |
| `Get-AudioDevice` | `gaudio` | -Name &lt;String&gt; | `audio_device` | Reads ALSA sound cards directly from /proc/asound/cards with PipeWire/WirePlumber detection. |
| `Get-GitStatus` | `ggs` | -Path &lt;String&gt; | `git_status` | Parses git status --porcelain=v1 -b into structured Git.StatusEntry objects. |
| `Get-GitLog` | `ggl` | -Count &lt;UInt64&gt;, -Path &lt;String&gt; | `git_commit` | Lists recent Git commits as structured Git.Commit objects. |
| `Get-GitBranch` | `ggb` | -Name &lt;String&gt;, -Path &lt;String&gt; | `git_branch` | Lists local Git branches as structured Git.Branch objects. |
| `Get-Port` | `gport` | -Port &lt;UInt64&gt;, -Protocol &lt;String&gt; | `listening_port` | Lists listening TCP and bound UDP ports mapped to owning PID and process name. |
| `Get-LoginSession` | `who`, `glogin` | — | `login_session` | Reports current user, desktop, session type, display, shell, and terminal from environment. |
| `Get-Font` | `gfont` | -Name &lt;String&gt; | `font_info` | Scans system and user font directories for .ttf, .otf, .woff2, and .ttc files. |
| `Get-ShellBenchmark` | `bench` | — | `benchmark_result` | Runs live micro-benchmarks for /proc scanning, wildMatch, and /sys/class/net scanning. |

<details>
<summary>Uush.Desktop Examples (10)</summary>

```sh
# Get-Flatpak
Get-Flatpak -Name *firefox*
# Get-Container
Get-Container -State running
# Get-AudioDevice
Get-AudioDevice
# Get-GitStatus
Get-GitStatus
# Get-GitLog
Get-GitLog -Count 5
# Get-GitBranch
Get-GitBranch
# Get-Port
Get-Port -Port 443
# Get-LoginSession
Get-LoginSession | Format-List
# Get-Font
Get-Font -Name *mono*
# Get-ShellBenchmark
Get-ShellBenchmark
```

</details>

## Uush.Text

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `Skip-Object` | `skip` | -Count &lt;Int64&gt;, -Last &lt;Int64&gt; | `any` | Skips the first -Count items (default 1) or the last -Last items from the pipeline. |
| `Get-Count` | `count` | — | `uint_val` | Returns the total number of items received from the pipeline as a UInt64. |
| `Reverse-Object` | `rev` | — | `any` | Reverses the order of items flowing through the pipeline. |
| `Format-Number` | `fnum` | -InputObject &lt;String&gt;, -Bytes &lt;Switch&gt;, -Percent &lt;Switch&gt; | `string` | Formats numbers with thousands separators, human byte units (-Bytes), or percentages (-Percent). |
| `ConvertTo-Lower` | `lower` | -InputObject &lt;String&gt; | `string` | Converts -InputObject or piped strings/TextLines to lowercase (ASCII-safe for UTF-8). |
| `ConvertTo-Upper` | `upper` | -InputObject &lt;String&gt; | `string` | Converts -InputObject or piped strings/TextLines to uppercase (ASCII-safe for UTF-8). |
| `Edit-String` | `replace`, `sed` | -Old &lt;String&gt;, -New &lt;String&gt;, -InputObject &lt;String&gt;, -CaseSensitive &lt;Switch&gt; | `string` | Replaces occurrences of -Old with -New across piped strings/TextLines or -InputObject (case-insensitive by default). |
| `Trim-String` | `trim` | -Chars &lt;String&gt;, -InputObject &lt;String&gt; | `string` | Trims leading and trailing whitespace (or custom -Chars) from piped strings/TextLines or -InputObject. |
| `Measure-String` | `wc` | -Path &lt;String&gt; | `string_stats` | Counts Lines, Words, Characters, and Bytes on -Path or piped TextLine/FileItem/String values. |
| `ConvertTo-UrlEncoded` | `urlencode` | -InputObject &lt;String&gt; | `string` | RFC-3986 percent-encodes -InputObject or piped strings. |
| `ConvertFrom-UrlEncoded` | `urldecode` | -InputObject &lt;String&gt; | `string` | Decodes URL percent-encoding (%XX and '+' as space) on -InputObject or piped strings. |
| `Get-Hash` | `strhash` | -InputObject &lt;String&gt;, -Algorithm &lt;String&gt; | `string` | Computes an uppercase hex cryptographic hash of -InputObject or piped strings. |
| `New-Password` | `genpass` | -Length &lt;Int64&gt;, -Count &lt;Int64&gt;, -NoSymbols &lt;Switch&gt; | `string` | Generates cryptographically random password(s) via Linux getrandom. |
| `ConvertFrom-Hex` | `unhex` | -InputObject &lt;String&gt; | `string` | Decodes a hexadecimal string (ignoring spaces, colons, and 0x prefixes) into a UTF-8 string. |

<details>
<summary>Uush.Text Examples (14)</summary>

```sh
# Skip-Object
Get-Process | Skip-Object -Count 5
# Get-Count
Get-ChildItem | Get-Count
# Reverse-Object
Get-Content notes.txt | Reverse-Object
# Format-Number
Format-Number 1234567
# ConvertTo-Lower
ConvertTo-Lower 'HELLO World'
# ConvertTo-Upper
ConvertTo-Upper 'hello World'
# Edit-String
Get-Content app.cfg | Edit-String 'http://' 'https://'
# Trim-String
Trim-String -InputObject '  padded  '
# Measure-String
Measure-String README.md
# ConvertTo-UrlEncoded
ConvertTo-UrlEncoded 'hello world & more=1'
# ConvertFrom-UrlEncoded
ConvertFrom-UrlEncoded 'hello+world%20%26%20more%3D1'
# Get-Hash
Get-Hash 'hello' -Algorithm BLAKE3
# New-Password
New-Password -Length 24 -Count 3
# ConvertFrom-Hex
ConvertFrom-Hex '0x68 65:6c 6c 6f'
```

</details>

## Uush.Kernel

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `Get-Partition` | `gpart` | -Name &lt;String&gt; | `partition_info` | Lists block partitions parsed directly from /proc/partitions. |
| `Get-Swap` | `gswap` | — | `swap_device` | Lists active swap devices and files parsed directly from /proc/swaps. |
| `Get-LoadAverage` | `loadavg` | — | `load_average` | Reports kernel load averages and task counts from /proc/loadavg. |
| `Get-Cgroup` | `gcg` | -Id &lt;Int64&gt; | `cgroup_info` | Reads cgroup membership from /proc/&lt;pid&gt;/cgroup and /sys/fs/cgroup/cgroup.controllers. |
| `Get-Limit` | `ulimit`, `glimit` | -Id &lt;Int64&gt; | `resource_limit` | Parses resource limits directly from /proc/&lt;pid&gt;/limits. |
| `Get-ProcessTree` | `pstree`, `gptree` | -Id &lt;Int64&gt; | `process_tree` | Builds a DFS-ordered process tree from /proc/&lt;pid&gt;/status. |
| `Get-Interrupt` | `girq` | -Top &lt;UInt64&gt; | `interrupt_info` | Sums per-CPU IRQ counters from /proc/interrupts sorted by TotalCount descending. |
| `Get-FileSystem` | `gfs` | -Name &lt;String&gt; | `filesystem_info` | Lists kernel-supported filesystems parsed directly from /proc/filesystems. |
| `Get-KernelLog` | `dmesg`, `gklog` | -Tail &lt;UInt64&gt;, -Filter &lt;String&gt; | `kernel_log_entry` | Reads recent kernel ring buffer messages via dmesg --color=never. |
| `Get-Syslog` | `glog` | -Tail &lt;UInt64&gt; | `log_entry` | Reads trailing lines from /var/log/messages, /var/log/syslog, or /var/log/emerge.log. |
| `Get-Capabilities` | `gcap` | -Id &lt;Int64&gt; | `process_caps` | Reads capability bitmasks, Seccomp mode, and NoNewPrivs from /proc/&lt;pid&gt;/status. |
| `Get-Namespace` | `gns`, `lsns` | -Id &lt;Int64&gt; | `namespace_info` | Reads Linux namespace symlink targets from /proc/&lt;pid&gt;/ns/*. |
| `Get-LoggedInUser` | `gwho` | — | `logged_in_user` | Reports active logged-in users from /proc/&lt;pid&gt;/loginuid, /proc/&lt;pid&gt;/stat, and /etc/passwd. |
| `Get-BootInfo` | `gboot` | — | `boot_info` | Reports boot firmware mode, PID 1 init name, uptime, and kernel command line. |

<details>
<summary>Uush.Kernel Examples (14)</summary>

```sh
# Get-Partition
Get-Partition -Name nvme*
# Get-Swap
Get-Swap
# Get-LoadAverage
Get-LoadAverage
# Get-Cgroup
Get-Cgroup -Id 1
# Get-Limit
Get-Limit
# Get-ProcessTree
Get-ProcessTree -Id 1
# Get-Interrupt
Get-Interrupt -Top 15
# Get-FileSystem
Get-FileSystem -Name *ext*
# Get-KernelLog
Get-KernelLog -Tail 20 -Filter usb
# Get-Syslog
Get-Syslog -Tail 25
# Get-Capabilities
Get-Capabilities
# Get-Namespace
Get-Namespace
# Get-LoggedInUser
Get-LoggedInUser
# Get-BootInfo
Get-BootInfo | Format-List
```

</details>

## Uush.Dev

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `Get-EnvPath` | `gpath` | — | `path_entry` | Splits $PATH into numbered entries with existence and entry counts. |
| `Find-Executable` | `which`, `fexe` | -Name &lt;String&gt; | `executable_info` | Searches all $PATH directories for matching executable files (supports * and ?). |
| `Get-GitDiff` | `ggd` | -Staged &lt;Switch&gt;, -Path &lt;String&gt; | `git_diff_stat` | Parses git diff --numstat into typed added/removed line stats. |
| `Get-GitTag` | `ggt` | -Path &lt;String&gt; | `git_tag` | Lists Git tags sorted by creator date descending. |
| `Get-GitRemote` | `ggr` | -Path &lt;String&gt; | `git_remote` | Lists configured Git remotes parsed from git remote -v. |
| `Get-ElfInfo` | `gelf` | -Path &lt;String&gt; | `elf_info` | Parses ELF headers in pure Zig from -Path or piped FileItem objects. |
| `Get-MimeType` | `gmime`, `file` | -Path &lt;String&gt; | `mime_info` | Detects file MIME type and format via magic bytes and extension. |
| `ConvertFrom-Ini` | `from-ini` | -Path &lt;String&gt; | `ini_entry` | Parses INI, .desktop, or .gitconfig content into section/key/value objects. |
| `ConvertFrom-Toml` | `from-toml` | -Path &lt;String&gt; | `toml_entry` | Parses lightweight TOML content into table/key/value/type objects. |
| `Find-DuplicateFile` | `fdup` | -Path &lt;String&gt;, -Recurse &lt;Bool&gt;, -NoRecurse &lt;Switch&gt;, -Force &lt;Switch&gt; | `duplicate_file` | Finds duplicate files by grouping size collisions and hashing with BLAKE3. |
| `Get-LineCount` | `loc`, `cloc` | -Path &lt;String&gt; | `loc_stat` | Recursively counts files, code lines, blank lines, and bytes grouped by extension. |
| `Test-Port` | `tport` | -Ports &lt;String&gt;, -Host &lt;String&gt;, -TimeoutMs &lt;Int64&gt; | `port_scan` | Scans TCP ports on a host using non-blocking socket connect and poll. |

<details>
<summary>Uush.Dev Examples (12)</summary>

```sh
# Get-EnvPath
Get-EnvPath | Where-Object { $_.Exists }
# Find-Executable
Find-Executable -Name 'py*'
# Get-GitDiff
Get-GitDiff -Staged
# Get-GitTag
Get-GitTag | Select-Object -First 10
# Get-GitRemote
Get-GitRemote
# Get-ElfInfo
Get-ElfInfo -Path /bin/sh
# Get-MimeType
Get-ChildItem | Get-MimeType
# ConvertFrom-Ini
ConvertFrom-Ini -Path app.ini
# ConvertFrom-Toml
ConvertFrom-Toml -Path Cargo.toml
# Find-DuplicateFile
Find-DuplicateFile -Path .
# Get-LineCount
Get-LineCount -Path src
# Test-Port
Test-Port -Host 127.0.0.1 -Ports 22,80,443 -TimeoutMs 250
```

</details>

## Uush.Object

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `New-Object` | `nobj` | -Property &lt;String&gt; | `object` | Creates a dynamic Uush.CustomObject from comma/semicolon-separated Key=Value pairs. |
| `Add-Member` | `am` | -Name &lt;String&gt;, -Value &lt;String&gt; | `object` | Appends a typed property onto every object in the pipeline. |
| `Select-Expand` | `expand` | -Property &lt;String&gt; | `any` | Extracts a single property from each piped object and emits its raw value. |
| `Get-Range` | `seq`, `range` | -Start &lt;Int64&gt;, -End &lt;Int64&gt;, -Step &lt;Int64&gt; | `int_val` | Generates an inclusive sequence of integers (capped at 100,000 items). |
| `Get-Timestamp` | `ts` | — | `timestamp_info` | Returns the current Unix epoch timestamp in seconds, milliseconds, and nanoseconds. |
| `Convert-Size` | `csize` | -Value &lt;String&gt; | `size_conversion` | Converts raw byte counts or unit literals (e.g. '1.5GB', '512MB') into binary units. |
| `Get-Calendar` | `cal` | -Year &lt;Int64&gt;, -Month &lt;Int64&gt; | `string` | Renders a formatted month calendar highlighting today's date with brackets. |
| `Get-Tree` | `tree` | -Path &lt;String&gt;, -Depth &lt;Int64&gt;, -Force &lt;Switch&gt; | `string` | Renders a Unicode directory tree sorted directories-first alphabetically. |
| `Get-Diff` | `gdiff` | -Path1 &lt;String&gt;, -Path2 &lt;String&gt;, -Context &lt;Switch&gt; | `diff_line` | Computes a line-by-line LCS diff between two files. |
| `Get-ShellStats` | `gstats` | — | `shell_stats` | Reports live PID, RSS memory, threads, open FDs, and cmdlet registry counts for uush. |

<details>
<summary>Uush.Object Examples (10)</summary>

```sh
# New-Object
New-Object 'Name=alpha,Count=42,Size=512MB,Active=true'
# Add-Member
New-Object 'Name=app' | Add-Member -Name Version -Value 2
# Select-Expand
Get-Process | Select-Expand Name
# Get-Range
Get-Range 1 10 -Step 2
# Get-Timestamp
Get-Timestamp
# Convert-Size
Convert-Size '1.5GB'
# Get-Calendar
Get-Calendar -Year 2026 -Month 12
# Get-Tree
Get-Tree -Path src -Depth 2
# Get-Diff
Get-Diff old.txt new.txt -Context
# Get-ShellStats
Get-ShellStats
```

</details>

## Uush.Ricing

| Cmdlet | Aliases | Parameters | Output Type | Summary |
| --- | --- | --- | --- | --- |
| `Set-Prompt` | `sprompt` | -Starship &lt;Switch&gt;, -OhMyPosh &lt;Switch&gt;, -Builtin &lt;Switch&gt;, -Auto &lt;Switch&gt;, -Command &lt;String&gt;, -RightCommand &lt;String&gt;, -Config &lt;String&gt;, -Osc133 &lt;String&gt;, -Osc7 &lt;String&gt;, -DarkMatter &lt;String&gt;, -Banner &lt;String&gt; | `custom` | Configures the prompt engine (Starship, Oh-My-Posh, builtin, auto, or custom) and OSC markers. |
| `Get-Prompt` | `gprompt` | — | `custom` | Displays the active prompt engine mode and terminal integration settings. |
| `Set-Alias` | `alias`, `sal` | -Name &lt;String&gt;, -Value &lt;String&gt; | `custom` | Defines or lists persistent user command aliases (supports POSIX name=value). |
| `Remove-Alias` | `unalias`, `ral` | -Name &lt;String&gt; | `null_val` | Removes a user-defined command alias. |
| `Set-Env` | `export` | -Name &lt;String&gt;, -Value &lt;String&gt; | `null_val` | Sets a live environment variable (supports POSIX KEY=VALUE). |
| `Remove-Env` | `unset` | -Name &lt;String&gt; | `null_val` | Removes a live environment variable from the shell environment. |
| `Set-Hook` | `shook` | -Event &lt;String&gt;, -Command &lt;String&gt;, -Clear &lt;Switch&gt; | `null_val` | Registers or clears shell lifecycle hooks (PreCmd, ChPwd, PreExec). |
| `Get-Hook` | `ghook` | -Event &lt;String&gt; | `custom` | Lists registered lifecycle hooks across PreCmd, ChPwd, and PreExec. |
| `Invoke-Zoxide` | `z` | -Query &lt;String&gt;, -Interactive &lt;Switch&gt; | `null_val` | Jumps to a frecent directory via zoxide (supports 'z', 'z -', local paths, and '-Interactive'). |
| `Select-Zoxide` | `zi` | -Query &lt;String&gt; | `null_val` | Opens an interactive zoxide directory picker (fzf) and jumps to the selected path. |
| `Get-Zoxide` | `zq` | -Query &lt;String&gt; | `zoxide_entry` | Queries zoxide directory frecency entries as typed Linux.ZoxideEntry objects. |

<details>
<summary>Uush.Ricing Examples (11)</summary>

```sh
# Set-Prompt
Set-Prompt -Starship -Osc133 on -Osc7 on
# Get-Prompt
Get-Prompt
# Set-Alias
alias ll='Get-ChildItem -Force'
# Remove-Alias
unalias ll
# Set-Env
export EDITOR=nvim
# Remove-Env
unset EDITOR
# Set-Hook
Set-Hook -Event ChPwd -Command 'zoxide add "$PWD"'
# Get-Hook
Get-Hook -Event ChPwd
# Invoke-Zoxide
z projects
# Select-Zoxide
zi
# Get-Zoxide
Get-Zoxide | Where-Object { $_.Score -gt 5 } | Select-Object -First 10
```

</details>
