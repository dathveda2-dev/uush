# Security Policy

## Supported Versions

Only the latest minor release line receives security fixes:

| Version | Supported |
| ------- | --------- |
| `0.6.x` | Yes       |
| `< 0.6` | No        |

## Reporting a Vulnerability

Please **do not** open a public GitHub issue for security vulnerabilities.

Instead, report vulnerabilities privately through GitHub Security Advisories:

- **https://github.com/dathveda2-dev/uush/security/advisories/new**

Please include:

1. A clear description of the issue and its potential impact.
2. Minimal reproduction steps or proof-of-concept command/pipeline.
3. The output of `uush --version` (or commit hash) and your Linux environment (`uname -sr`).

We will acknowledge reports as quickly as possible and coordinate a fix and advisory once verified.

## Security & Safety Design Notes

`uush` is a local user shell that executes commands with the privileges of the invoking user. Built-in safety measures include:

- `Stop-Process` refuses PID `<= 1` and supports `-WhatIf` dry runs.
- `Remove-Item` refuses unsafe target paths (`/`, `.`, `..`).
- `Set-Alias` performs single-pass expansion to prevent recursive alias loops.
- `install.sh` never silently modifies `~/.bashrc`, `~/.zshrc`, or other shell startup files.
- Always review untrusted `~/.uushrc` scripts or pipelines before executing them (use `uush --no-rc` to start without loading startup files).
