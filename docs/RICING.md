# Ricing & Customization Guide

`uush` (`v0.6.0`) ships first-class prompt, hook, alias, environment, and terminal-integration support inside the `Uush.Ricing` module (`src/ricing.zig`). Everything is configurable live from the prompt or persistently via startup files.

See also: [Cmdlet Reference (`CMDLETS.md`)](./CMDLETS.md#uushricing) · [Architecture (`ARCHITECTURE.md`)](./ARCHITECTURE.md)

---

## Configuration Files

In interactive sessions (unless `--no-rc` is passed), `uush` sources two startup files in order if they exist:

1. `~/.uushrc`
2. `~/.config/uush/init.uush`

Missing files are silently skipped. To reload changes into a running shell:

```sh
source ~/.uushrc
# or
source ~/.config/uush/init.uush
```

### Live Environment & Aliases

Both `Verb-Noun` cmdlets and POSIX-style shorthands are built in:

```sh
# Environment variables (live and propagated to child processes)
export EDITOR=nvim
Set-Env -Name PAGER -Value "less -R"
unset OLD_VAR
Remove-Env -Name TMP_FLAG

# User aliases (single-pass expansion prevents self-recursion like ls -> ls --color=auto)
alias ll='Get-ChildItem -Force'
Set-Alias -Name gs -Value 'Get-GitStatus'
Set-Alias                   # list all defined user aliases
unalias ll
Remove-Alias -Name gs
```

You can also disable the startup banner either in `~/.uushrc` (`Set-Prompt -Banner off`) or via environment variable (`UUSH_NO_BANNER=1`), and disable ANSI colors with `NO_COLOR=1`.

---

## Prompt Engines (`Set-Prompt` / `Get-Prompt`)

Inspect the current prompt configuration as a typed `Uush.PromptConfig` object:

```sh
Get-Prompt
```

Fields: `Mode`, `StarshipDetected`, `CustomCommand`, `Osc133`, `Osc7`, `Banner`.

`Set-Prompt` accepts the following parameters:

| Parameter | Short | Type | Description |
| --- | --- | --- | --- |
| `-Starship` | — | Switch | Enable Starship prompt rendering |
| `-OhMyPosh` | — | Switch | Enable Oh-My-Posh prompt rendering |
| `-Builtin` | — | Switch | Use the compact built-in `uush` prompt |
| `-Auto` | — | Switch | Auto-detect Starship on color, non-`dumb` terminals (default) |
| `-Command` | `-c` | String | Custom shell command template for the left prompt |
| `-RightCommand` | — | String | Right prompt command template or `'starship'` |
| `-Config` | — | String | Path to an Oh-My-Posh config file (`--config=<path>`) |
| `-Osc133` | — | String | Enable/disable OSC 133 semantic prompt marks (`on`\|`off`, `true`\|`false`, `1`\|`0`, `yes`\|`no`) |
| `-Osc7` | — | String | Enable/disable OSC 7 working-directory reporting (`on`\|`off`, `true`\|`false`, `1`\|`0`, `yes`\|`no`) |
| `-Banner` | — | String | Enable/disable interactive startup banner (`on`\|`off`, `true`\|`false`, `1`\|`0`, `yes`\|`no`) |

You can also override the initial mode before startup with `UUSH_PROMPT` (`auto`, `builtin`, `starship`, `oh-my-posh`, `omp`, or `custom`).

### Starship (Auto-Detected)

On startup, `uush` sets `STARSHIP_SHELL=uush` and checks whether `starship` is executable on `$PATH`. In default `auto` mode, Starship is used automatically on color terminals (when `NO_COLOR` is unset and `TERM` is not `dumb`).

When rendering, `uush` invokes:

```text
starship prompt [--right] --status=<last_exit> --cmd-duration=<ms> --terminal-width=<cols> --path=<cwd>
```

with `STARSHIP_SHELL=uush` (and `TERM=xterm-256color` if `TERM` is unset). If `starship` fails or returns empty output, `uush` falls back cleanly to the built-in prompt.

- **Multi-line prompts:** Supported natively — `splitMultilinePrompt()` prints everything up to the last newline as a static prefix and treats the final line as the live editable prompt.
- **Right prompt:** Pass `-RightCommand starship` to render Starship's `--right` segment alongside the left prompt:

```sh
Set-Prompt -Starship -RightCommand starship
```

Sample `~/.config/starship.toml` snippet tuned for `uush`:

```toml
# ~/.config/starship.toml
format = "$directory$git_branch$git_status$cmd_duration$line_break$character"
right_format = "$time"

[character]
success_symbol = "[uush >](bold #8B5CF6)"
error_symbol = "[✗ >](bold red)"

[cmd_duration]
min_time = 1000
format = "took [$duration](bold #C026D3) "

[directory]
truncation_length = 4
style = "bold cyan"

[time]
disabled = false
format = "[$time](dimmed white)"
```

### Oh-My-Posh

Enable Oh-My-Posh with your default or custom config:

```sh
# Default theme
Set-Prompt -OhMyPosh

# Custom theme config file
Set-Prompt -OhMyPosh -Config ~/.config/oh-my-posh/uush.omp.json
```

Under the hood, `uush` invokes:

```text
oh-my-posh print primary --shell=plain --error=<last_exit> --execution-time=<ms> --terminal-width=<cols> --pwd=<cwd> [--config=<path>]
```

and falls back to the built-in prompt if the binary fails or produces empty output.

### Built-In & Custom Prompts

Switch back to the zero-subprocess built-in prompt (`uush ~/path > `, displaying `✗` on non-zero exit and command duration when `>= 1000 ms`, styled in UU-Matter violet `#8B5CF6` / magenta `#C026D3` when color is enabled):

```sh
Set-Prompt -Builtin
```

For a custom command prompt (executed via `/bin/sh -c`), use `-Command` (or `-RightCommand`). The following template tokens are expanded before execution:

| Token | Value |
| --- | --- |
| `{status}` | Last exit code (`0`–`255`) |
| `{duration}` | Last command duration in milliseconds |
| `{cols}` | Terminal width in columns |
| `{cwd}` | Current working directory |

```sh
Set-Prompt -Command 'printf "[%s] %s (%sms) > " "{status}" "{cwd}" "{duration}"'
Set-Prompt -RightCommand 'date +%H:%M:%S'
```

---

## Lifecycle Hooks (`Set-Hook` / `Get-Hook`)

`uush` supports three lifecycle events:

| Event | When it fires |
| --- | --- |
| `PreCmd` | Immediately before rendering each interactive prompt |
| `ChPwd` | Immediately after the working directory changes (`$PWD` is updated first) |
| `PreExec` | Immediately before executing a command line |

Hooks are stored in registration order per event and can be inspected or cleared:

```sh
# List all hooks (or filter by event)
Get-Hook
Get-Hook -Event ChPwd

# Clear all hooks for an event
Set-Hook -Event ChPwd -Clear
```

### Native `zoxide` Integration (`z`, `zi`, `zq`)

When `zoxide` is found on `$PATH`, `uush` automatically tracks directory changes via `zoxide add` (opt out with `export UUSH_NO_ZOXIDE=1`) and exposes three built-in `Uush.Ricing` cmdlets—zero shell init glue required:

| Cmdlet | Alias | Behavior |
| --- | --- | --- |
| `Invoke-Zoxide` | `z` | Jump to a frecent directory (`z`, `z -` for `$OLDPWD`, local paths like `z src`, fuzzy `z myproj`, or `z -i` for interactive mode) |
| `Select-Zoxide` | `zi` | Open the interactive `zoxide` + `fzf` directory picker and jump directly |
| `Get-Zoxide` | `zq` | Emit `zoxide` scores as typed `Linux.ZoxideEntry` objects (`Score`, `Path`) |

```sh
# Jump directly by frecency, go back, or pick interactively
z myproj
z -
zi

# Query your zoxide database as typed objects
Get-Zoxide | Where-Object { $_.Score -gt 5 } | Select-Object -First 10
```

You can still register custom `ChPwd` hooks (for example, `direnv` or terminal title updates) alongside automatic `zoxide` tracking.

---

## Terminal Integration (OSC 7 & OSC 133)

Both OSC 7 and OSC 133 are **enabled by default** on color TTY sessions (and suppressed automatically when `NO_COLOR` is set or stdout is not a TTY):

- **OSC 7** (`\x1b]7;file://<hostname><url-encoded-cwd>\x07`): reports the current working directory before each prompt so terminals open new tabs/splits in the same directory.
- **OSC 133** (`A` prompt start, `B` command start, `C` command executed, `D;<exit_code>` command finished): enables prompt-to-prompt jumping, command-output selection, and desktop notifications for long-running commands.

Toggle either sequence dynamically via `Set-Prompt`:

```sh
# Disable OSC 133 if your terminal misinterprets semantic marks
Set-Prompt -Osc133 off

# Re-enable both explicitly
Set-Prompt -Osc133 on -Osc7 on
```

### Terminal Emulator Compatibility

| Terminal | OSC 7 (CWD tracking) | OSC 133 (Prompt marks) | Notes |
| --- | --- | --- | --- |
| **Kitty** | Supported | Supported | Prompt jumping (`ctrl+shift+z`/`x`) and output selection work out of the box |
| **Ghostty** | Supported | Supported | Native tab/split CWD inheritance and prompt jump navigation |
| **WezTerm** | Supported | Supported | `spawn_tab` CWD tracking and `ScrollToPrompt` actions |
| **Alacritty** | Supported | Supported (v0.13+) | OSC 7 updates title/new-instance CWD; OSC 133 supports vi-mode prompt jumps |
| **Foot** | Supported | Supported | Native `prompt-prev`/`prompt-next` and `show-urls-copy` integration |
| **Konsole** | Supported | Supported | Semantic shell integration markers and tab CWD tracking |

---

## Complete Example `~/.uushrc`

```sh
# Prompt: Starship with right prompt + terminal integration
Set-Prompt -Starship -RightCommand starship -Osc7 on -Osc133 on -Banner on

# Track visited directories with zoxide
Set-Hook -Event ChPwd -Command 'zoxide add "$PWD"'

# Environment
export EDITOR=nvim
export PAGER="less -R"

# Aliases
alias ll='Get-ChildItem -Force'
alias gs='Get-GitStatus'
alias ports='Get-Port | Sort-Object -Property Port'
```
