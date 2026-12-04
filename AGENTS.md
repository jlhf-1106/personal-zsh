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

### Claude Code & Antigravity CLI Status Lines
- **Claude Code**: Details in `config/claude/AGENTS.md` (loaded when working under `config/claude/`). Tests: `tests/claude_statusline.bats`.
- **Antigravity CLI (`agy`)**: Details in `config/antigravity/AGENTS.md` (loaded when working under `config/antigravity/`). Tests: `tests/antigravity_statusline.bats`. Both installers share `_setup_cli_statusline` in `scripts/install/config.sh`.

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
- On WSL, `install_fonts` warns that the Nerd Font must be installed on Windows (the Windows terminal only sees Windows fonts).
- OMZ themes are disabled (`ZSH_THEME=""` in `zshrc.template`).
- Syntax highlighting styles and fzf init (`fzf --zsh`, apt-file fallback) are defined in `config/plugins/zsh-plugins.zsh`.
- Esc Esc (prepend/remove `sudo`) comes from the OMZ `sudo` plugin, always enabled in `common.sh`. Do not bind plain keys like space.

## Agent Guidelines (all tools)
- **Source of truth**: `zshrc.template` is the source of truth for the linked `~/.zshrc`.
- **Verification**: Check shell syntax with `zsh -n <file>` (or `bash -n` for `.sh` scripts) and run the Bats suite with `pnpm test`. CI (`.github/workflows/test.yml`) runs the same syntax checks and the full suite on Ubuntu, macOS and WSL, Node 22, for every PR.

## AI Agent Configuration

`AGENTS.md` (this file, at the repository root) is the **single source of truth** for agent instructions. Tool-specific files only point back to it; never duplicate content into them.

| Path | Purpose | Used by |
| --- | --- | --- |
| `AGENTS.md` | Shared project instructions | Codex, Antigravity, Cursor, GitHub Copilot, Windsurf, Zed, Jules, Amp, Aider, etc. |
| `CLAUDE.md` | Imports `AGENTS.md` and `.agents/rules/*.md` via `@` (+ Claude-only notes) | Claude Code |
| `.agents/rules/` | Shared project rules (`ponytail.md`, `readme.md`; `trigger: always_on`) | Antigravity (native), Claude Code (via `CLAUDE.md`) |
| `config/claude/AGENTS.md`, `config/claude/CLAUDE.md` | Claude status line details; `CLAUDE.md` imports `@AGENTS.md`, loaded only under `config/claude/` | All tools / Claude Code |
| `config/antigravity/AGENTS.md`, `config/antigravity/CLAUDE.md` | Antigravity CLI status line details; `CLAUDE.md` imports `@AGENTS.md`, loaded only under `config/antigravity/` | All tools / Claude Code |
| `scripts/AGENTS.md`, `scripts/CLAUDE.md` | Details for `scripts/` only (PATH migration); `scripts/CLAUDE.md` imports `@AGENTS.md`, loaded only when working under `scripts/` | All tools / Claude Code |
| `package.json` → `@caveman-ai/cli` | Dev-only Caveman CLI: `pnpm caveman <agent>` wraps an agent with local context compression (Node 22.13+) | Claude Code, Codex, Gemini CLI, Aider, OpenCode, … |

- **Skills**: none at project level; `caveman`, `ponytail*` and `board-sync` are user-level (`~/.claude/skills`, `~/.agents/skills`, `~/.gemini/config/skills`). Do not add project skills that duplicate them.
- **Scope**: The Caveman CLI is tooling for *developing this repo*. It is not an installer feature: never add it to `install.sh`, `scripts/install/` or `config/`.
- **Local settings** (`.claude/settings.local.json`, `CLAUDE.local.md`) are git-ignored.

## Agent Mandates

### Documentation Maintenance
- **Mandatory Update**: Every time an agent makes a functional or structural change to the project, they **MUST** immediately update:
    - `README.md`: To ensure user-facing documentation is current.
    - `AGENTS.md`: To ensure shared context for other agents remains accurate.
- **Consistency**: Ensure that technical details (aliases, paths, features) are synchronized across all documentation files.
