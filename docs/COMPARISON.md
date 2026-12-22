# Shell Comparison: `uush` vs Bash / Zsh, Nushell, and PowerShell

Every shell optimizes for a different trade-off. This page compares **`uush` (`v0.6.0`)** honestly against **Bash / Zsh**, **Nushell**, and **PowerShell on Linux**.

See also: [Architecture (`ARCHITECTURE.md`)](./ARCHITECTURE.md) · [Cmdlet Reference (`CMDLETS.md`)](./CMDLETS.md) · [Ricing Guide (`RICING.md`)](./RICING.md)

---

## Feature Matrix

| Feature | `uush` (`v0.6.0`) | Bash / Zsh | Nushell | PowerShell (Linux / `pwsh`) |
| --- | --- | --- | --- | --- |
| **Language / Runtime** | Zig `0.17.1` (single static binary) | C | Rust | C# / .NET CLR |
| **Binary / Install Size** | **~2.7 MB** | ~1.2–2 MB (dynamic) | ~20–40 MB | ~170+ MB (with runtime) |
| **Cold Start** | **~1.1 ms** (typically < 2 ms) | ~2–10 ms (depends on rc/plugins) | ~10–30 ms | ~200–500 ms |
| **Pipeline Model** | Typed `Value` / `Object` streams with `TypeInfo` schemas | Raw byte streams | Typed tables / records (functional dataflow) | Live .NET objects with methods & events |
| **Live Runtime Reflection** | Yes (`Get-Command`, `Get-Member`, `Get-Help`, 107 `TypeInfo` schemas) | No (ad-hoc `--help` / `man`) | Partial (`help`, `describe`, `schema`) | Yes (full .NET reflection) |
| **Direct Linux OS Providers** | Yes (204 cmdlets: `/proc`, `/sys`, `statfs(2)`, `AF_NETLINK`, OpenRC/systemd, Portage/dpkg/pacman/Flatpak, ELF, BLAKE3) | None (relies on external coreutils) | Mostly basic fs/sys (`ls`, `ps`, `sys`); relies on external tools for deep OS introspection | Limited on Linux (many modules are Windows-oriented) |
| **Starship / Oh-My-Posh Ricing** | First-class (`auto` Starship detection, `Set-Prompt`, `Set-Hook`, OSC 7 & OSC 133) | Supported via shell init scripts / plugins | Supported via `env.nu` / `config.nu` | Supported via `$PROFILE` |
| **POSIX Fallback** | Smart short-alias fallback (`ls -la`, `git status`), `!cmd` bypass, `&&`, `||`, `;`, `$(...)` | Native POSIX (Bash) / mostly POSIX (Zsh) | Separate syntax; external commands run explicitly | Non-POSIX syntax; external commands run with quoting caveats |
| **Streaming FS Walk** | Yes (`O(depth)` RAM `streamGetChildItem`, skips `/proc`/`/sys`/`/dev`/`/run`, early stop on `Select-Object -First N` & `Ctrl+C`) | External (`find` streams lines) | Streaming iterators (varies by command) | `Get-ChildItem` streams objects (`.NET` overhead) |

*(Numbers for Bash/Zsh, Nushell, and PowerShell are representative ranges on typical modern Linux desktops and vary by configuration, plugins, and distribution packaging.)*

---

## When to Choose Each Shell

### Choose `uush` when:
- You want **structured, self-describing Linux pipelines** (`Get-Process | Where-Object { $_.MemoryBytes -gt 500MB }`) without paying .NET startup latency or memory cost.
- You value **tiny binary size and instant startup** (~2.7 MB, ~1.1 ms cold start) with zero external runtime dependencies.
- You inspect Linux internals frequently — processes, cgroups, namespaces, `AF_NETLINK` routes/IPs, OpenRC/systemd services, Portage/dpkg/pacman/Flatpak packages, listening ports, ELF headers, and BLAKE3 duplicate scans are all built in.
- You want **Starship, Oh-My-Posh, zoxide, and OSC 7/133** working out of the box alongside familiar Linux muscle memory (`&&`, `||`, `;`, `export`/`unset`, `alias`/`unalias`, `ls -la`, `git status`).
- You want deterministic `O(depth)` recursive filesystem walks that cancel immediately on `Select-Object -First N` or `Ctrl+C`.

### Choose Bash or Zsh when:
- You need **100% POSIX script compatibility** or are writing portable automation scripts (`#!/bin/sh`, `#!/usr/bin/env bash`) that must run on any machine.
- You rely heavily on existing massive ecosystems like Oh-My-Zsh, Prezto, bash-completion packages, or shell-specific prompt frameworks.
- You need full job control (`fg`/`bg`/`jobs`/suspended pipeline management) for complex interactive multiplexer workflows.

### Choose Nushell when:
- You want a mature, cross-platform structured data shell with rich **data-wrangling ergonomics** (SQLite, Parquet, HTTP, wide format plugin ecosystem, custom closures, dataframes/Polars plugins).
- You prefer a functional, Rust-inspired expression language (`ls | where size > 10mb | sort-by modified`) over `Verb-Noun` + `-Param` + `$_` syntax.
- You want strong static/schema diagnostics and a large community plugin ecosystem across Linux, macOS, and Windows.

### Choose PowerShell (`pwsh`) when:
- You need **full `.ps1` script compatibility** or administer mixed Windows/Azure/Microsoft 365/VMware estates from Linux.
- You need deep access to the **.NET standard library** and PowerShell Gallery modules (`Az`, `VMware.PowerCLI`, `Pester`, etc.).
- You need rich object methods, classes, eventing, and enterprise remoting (`WinRM`/SSH PowerShell sessions).

---

## Summary

`uush` does **not** try to replace POSIX scripts (`#!/bin/sh`), replicate Nushell's data-science plugin ecosystem, or emulate Windows PowerShell (`.ps1` / .NET). It occupies a focused niche: a **fast, tiny, Linux-native object shell** that adopts discoverable `Verb-Noun` + `-Param` + `$_` reflection ergonomics while speaking directly to the Linux kernel and fitting right into a modern riced terminal.
