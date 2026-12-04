# Shared Agent Reference: personal-zsh

This file provides core context and guidelines for AI agents (Gemini, Claude, etc.) working on the `personal-zsh` project.

## Core Project Context
- **Purpose**: Portable, modular Zsh configuration for Linux, macOS, and WSL.
- **Base**: Oh My Zsh.
- **Prompt**: Fast, cross-shell [Starship](https://starship.rs) prompt using the **Gruvbox Rainbow** preset (`config/starship.toml` deployed to `~/.config/starship.toml`).

## Key Workflows

### Installation
- **Entry point**: `install.sh`.
- **Zsh itself**: `select_features` adds `zsh` to the Homebrew deps when missing; `set_default_shell` (`deps.sh`, last install step) asks once (`ENABLE_CHSH`) and runs `chsh` when zsh is not the login shell (OMZ runs `--unattended`, which skips it).
- **Modular Logic**: The installer is organized into scripts in `scripts/install/`:
    - `features.sh`: Interactive feature selection and preference loading. Use `add_brew_dep <formula>` when a feature needs a tool another feature may also add (e.g. AWS and FZF both need `fzf`).
    - `deps.sh`: Installation of Homebrew, OMZ, Starship, and custom plugins. OMZ is installed with `ZSH="$HOME/.oh-my-zsh" KEEP_ZSHRC=yes` so it never touches `.zshrc`. `check_brew` looks for a fresh `brew` in `/opt/homebrew`, `/usr/local` and `/home/linuxbrew/.linuxbrew`.
- **Guards** (`install.sh`): exits if `ZDOTDIR` is set to anything but `$HOME`; skips `generate_zshrc` when `~/.oh-my-zsh/oh-my-zsh.sh` is missing.
    - `config.sh`: Deployment of Starship configuration, modular configs, and fonts. `generate_zshrc` always moves the old `~/.zshrc` (file or symlink) to `~/.zsh_config/backups/` first; `setup_starship` does the same for a `~/.config/starship.toml` that differs from the repo's.
- **Preferences**: Persists preferences in `.zsh_plugins.env` (git-ignored, per machine; never commit it).

### Claude Code Status Line
- **Feature** `CLAUDE_STATUSLINE` (optional, adds `jq` via `add_brew_dep`). `setup_claude_statusline` (`config.sh`) copies `config/claude/statusline-command.sh` to `~/.claude/` and sets `statusLine` in `~/.claude/settings.json` with `jq`, keeping other keys; backs up the old file to `~/.zsh_config/backups/`, never rewrites invalid JSON.
- **Script**: mirrors the Starship segments (glyphs read at runtime from `~/.config/starship.toml`; palette hardcoded, text pure white), then flush right a 5h usage bar (yellow `#dd9b1b`; `rate_limits` only arrives after the first reply, so the last value is cached with its `resets_at` in `~/.cache/claude-statusline/five` and reused until that window resets, else an empty `--%` placeholder), the model (orange `#eb6a1d`) and the effort level from `effort.level` (red `#c22144`; hidden when the payload has none). Right margin `STATUSLINE_MARGIN` (default 6). Runs on every refresh, so keep forks to a minimum (one `jq`, one `awk`, three `git`, plus one `date +%s` only when falling back to the 5h cache) and no slow commands; `node --version` is cached 5 min in `~/.cache/claude-statusline/`. It must run on macOS's Bash 3.2: no `printf '%(…)T'`, and never an extglob `${s//…/}` to strip ANSI codes (seconds on these strings; use the loop). Percentages are rounded in `jq`, never with `printf %.0f` (breaks under comma-decimal locales). Every `jq` path step uses `?` (`.a?.b?`): all fields come from one `jq` call, so one field with an unexpected type must not blank the whole line; `effort` is accepted as `{level}` or a plain string. The installed `statusLine.command` quotes the path because `$HOME` may contain spaces.
- **Tests**: `tests/claude_statusline.bats`.

### PATH Migration
- **Manual only**: `scripts/migrate_path.sh` is run by hand from the repo, never at shell startup: moved lines lose variables defined earlier in `.zshrc` and lose PATH priority (macOS `path_helper` and `brew shellenv` run after `.zshenv`), so the user must review the dry run first. Details: `scripts/AGENTS.md`.

### Modular Configuration
- **Selective Deployment**: `install.sh` copies files to `~/.zsh_config/` **selectively** based on the enabled features in `.zsh_plugins.env`. A rerun replaces the `*.zsh` files but never deletes `~/.zsh_config/backups/`.
- **Dynamic Plugins**: `zshrc.template` contains a `_DYNAMIC_PLUGINS_` placeholder that is replaced during installation with the list of Oh My Zsh plugins corresponding to the selected features.
- **Rule**: Never modify `~/.zshrc` directly; add/edit files in `config/`.
- **Rule**: Each tool or logical set **MUST** have its own `.zsh` file, unless the OMZ plugin covers it completely (e.g. Azure, Angular, Extract use only their OMZ plugin).
- **Rule**: Do not add a `.zsh` file for something an enabled OMZ plugin already does (completion, aliases, functions). Never run slow commands (e.g. `ng completion script`, `docker ...`) at shell startup.

## Development Conventions

### Scripting
- Use `[[ -s "file" ]]` for existence and size checks.
- For in-place edits in installer scripts use `sed_inplace <expr> <file>` (`common.sh`); never branch on OS for `sed -i`.

### Java (SDKMAN!)
- Use the `jv` helper function for version switching.
- Auto-installs Java 21 (`21-tem`) upon SDKMAN! installation.
- On macOS, `install_sdkman` calls `check_brew` first, then uses Homebrew's Bash 4+ for the SDKMAN! installer.
- Use `.sdkmanrc` for project-specific versions.

### Theming & Prompt
- Prompt is managed via **Starship** using the **Gruvbox Rainbow** preset (`config/starship.toml`).
- OMZ themes are disabled (`ZSH_THEME=""` in `zshrc.template`).
- Syntax highlighting styles and fzf init (`fzf --zsh`, apt-file fallback) are defined in `config/plugins/zsh-plugins.zsh`.
- Esc Esc (prepend/remove `sudo`) comes from the OMZ `sudo` plugin, always enabled in `common.sh`. Do not bind plain keys like space.

## Agent Guidelines (all tools)
- **Search first**: Look for the relevant modular file in `config/` before suggesting changes.
- **Source of truth**: `zshrc.template` is the source of truth for the linked `~/.zshrc`.
- **Verification**: Check shell syntax with `zsh -n <file>` (or `bash -n` for `.sh` scripts) and run the Bats suite with `pnpm test`. CI (`.github/workflows/test.yml`) runs the same syntax checks and the full suite on Ubuntu, macOS and WSL, Node 22, for every PR.
- **Snippets**: Be mindful of the modular nature of the config when providing code snippets.
- **Paths**: Use absolute paths or paths relative to the project root when suggesting commands.

## AI Agent Configuration

`AGENTS.md` (this file, at the repository root) is the **single source of truth** for agent instructions. Tool-specific files only point back to it; never duplicate content into them.

| Path | Purpose | Used by |
| --- | --- | --- |
| `AGENTS.md` | Shared project instructions | Codex, Antigravity, Cursor, GitHub Copilot, Windsurf, Zed, Jules, Amp, Aider, etc. |
| `CLAUDE.md` | Imports `AGENTS.md` via `@AGENTS.md` (+ Claude-only notes) | Claude Code |
| `scripts/AGENTS.md`, `scripts/CLAUDE.md` | Details for `scripts/` only (PATH migration); `scripts/CLAUDE.md` imports `@AGENTS.md`, loaded only when working under `scripts/` | All tools / Claude Code |
| `.gemini/settings.json` | Sets `context.fileName` to `AGENTS.md` | Gemini CLI |
| `.agents/skills/<name>/SKILL.md` | Shared [Agent Skills](https://agentskills.io) | Antigravity, Codex, Gemini CLI, Cursor, Copilot |
| `.claude/skills` | Symlink to `../.agents/skills` | Claude Code |
| `.agents/rules/`, `.agents/workflows/` | Optional Antigravity-only rules/workflows (create only if needed) | Antigravity |
| `skills-lock.json` | Lockfile for skills installed with the `skills` CLI | `npx skills` |
| `package.json` → `@caveman-ai/cli` | Dev-only Caveman CLI: `pnpm caveman <agent>` wraps an agent with local context compression (Node 22.13+) | Claude Code, Codex, Gemini CLI, Aider, OpenCode, … |

- **Installed skills**: `caveman`, `ponytail` (+ `ponytail-audit`, `ponytail-debt`, `ponytail-gain`, `ponytail-help`, `ponytail-review`).
- **Project skill** `board-sync` (`.agents/skills/board-sync/`): moves board tickets through the columns (`scripts/move.sh`) and reads/sets the org's native **Priority** issue field (`scripts/priority.sh`; Urgent > High > Medium > Low, never labels). Pick work by priority with `priority.sh list ready`. Every issue/PR gets one type label (`bug`, `enhancement`, `documentation`, `performance`, `refactor`, `tests`, `ci`, `chore`, matching the commit prefix); reuse existing labels, create one only when none fits, and the PR mirrors its issue's labels.
- **Installing third-party skills**: `npx skills add <owner/repo> --skill '*' --agent antigravity` writes to `.agents/skills/` and records the source in `skills-lock.json`; update with `npx skills update -p`.
- **Scope**: Ponytail, caveman and the Caveman CLI are tooling for *developing this repo*. They are not installer features: never add them to `install.sh`, `scripts/install/` or `config/`.
- **Adding a skill**: Create `.agents/skills/<name>/SKILL.md` (YAML frontmatter with `name` and `description`). It becomes available to every tool above automatically.
- **Do not add** a `GEMINI.md`: Antigravity reads both `GEMINI.md` and `AGENTS.md`, so it would load duplicated context.
- **Local settings** (`.claude/settings.local.json`, `CLAUDE.local.md`, `.gemini/.env`) are git-ignored.

## Agent Mandates

### Documentation Maintenance
- **Mandatory Update**: Every time an agent makes a functional or structural change to the project, they **MUST** immediately update:
    - `README.md`: To ensure user-facing documentation is current.
    - `AGENTS.md`: To ensure shared context for other agents remains accurate.
- **Consistency**: Ensure that technical details (aliases, paths, features) are synchronized across all documentation files.
