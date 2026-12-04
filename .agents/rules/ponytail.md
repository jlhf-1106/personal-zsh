---
trigger: always_on
---

# Ponytail: smallest complete change

Apply the user-level `ponytail` skill (level `full`) to every coding task in this repo. Do not copy its text here.

Project specifics:

- Before adding code, look for the existing modular file in `config/` and the helpers in `scripts/install/` (`common.sh`: `sed_inplace`, `add_brew_dep`). Reuse them.
- Zsh/Bash only: no new runtime or dependency. `.sh` scripts must run on macOS's Bash 3.2.
- Never add slow commands to shell startup (`ng completion`, `docker ...`).
- New non-trivial logic gets a Bats test in `tests/`. Verify with `zsh -n <file>` / `bash -n <file>` and `pnpm test`.
- A known limit gets a comment `shortcut: <limit>, <when to upgrade>` (read by `ponytail-debt`).
- End the reply with one or two lines: what you skipped or did not check, and any risk.
