# `uush` — UU-Shell

> *Like UU-Matter from IC2: universal, shapeless data that materializes into any object on your system.*

`uush` is a deterministic, self-describing, **object-based Linux shell** written in **Zig**. It brings PowerShell's introspection model (`Verb-Noun`, `Get-Command`, `Get-Member`, `Get-Help`, typed parameter binding, and PowerShell expression syntax) natively to Linux using direct OS providers (`/proc`, `/sys`, syscalls, Netlink, and D-Bus introspection XML) with clean POSIX fallback.

See [`SPEC.md`](./SPEC.md) for the full architecture and roadmap.

## Example (Target Syntax)

```powershell
uush> Get-Command -Verb Get
uush> Get-Process | Where-Object { $_.MemoryBytes -gt 500MB } | Sort-Object -Property CpuNs -Descending | Select-Object -First 5 Name, Pid, MemoryBytes
uush> Get-Service -Name sshd | Get-Member
uush> Get-NetAdapter | Where-Object { $_.State -eq "Up" }
```

## Build & Test (`zig-unchained`)

Requires **Zig 0.17.1+**.

```sh
zig build -Doptimize=ReleaseFast
zig build test
```

Release builds use our `zig-unchained` flags: `.cpu_model = .native`, `exe.lto = .full`, `.single_threaded = true`, `.strip = true`, and `.omit_frame_pointer = true`.

## Status

Early scaffold — see the MVP Roadmap in [`SPEC.md`](./SPEC.md).

## License

MIT
