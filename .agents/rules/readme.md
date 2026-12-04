---
trigger: always_on
---

# README maintenance

When a change touches behavior or structure, update the docs in the same change:

- `README.md`: anything user-facing (features, aliases, plugins, install flow, prompt, status line, paths, environment variables in `.zsh_plugins.env`).
- `AGENTS.md`: anything an agent needs to know (installer scripts in `scripts/install/`, rules, conventions, workflows).
- `config/claude/AGENTS.md`: only for `config/claude/` changes (Claude Code status line).
- `config/antigravity/AGENTS.md`: only for `config/antigravity/` changes (Antigravity CLI status line).
- `scripts/AGENTS.md`: only for `scripts/` changes (PATH migration).

Keep aliases, paths and feature names identical across these files. A pure refactor or test-only change needs no doc edit.
