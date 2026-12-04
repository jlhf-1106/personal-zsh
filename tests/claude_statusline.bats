#!/usr/bin/env bats

setup() {
    load 'helpers/load'
    load 'helpers/mocks'
    setup_mocks

    export REPO_DIR="$BATS_TEST_DIRNAME/.."
    export HOME="$BATS_TMPDIR/home"
    mkdir -p "$HOME"

    source "$REPO_DIR/scripts/install/common.sh"
    source "$REPO_DIR/scripts/install/config.sh"
    export CONFIG_DEST="$HOME/.zsh_config"

    SUMMARY_SUCCESS=()
    SUMMARY_FAILED=()
    INSTALL_CLAUDE_STATUSLINE=true
}

teardown() {
    rm -rf "$MOCK_BIN_DIR" "$HOME"
}

SCRIPT_REL="config/claude/statusline-command.sh"

# ═══════════════════════════════════════════════════════
# Script
# ═══════════════════════════════════════════════════════

@test "statusline script exists and has valid bash syntax" {
    assert_file_exists "$REPO_DIR/$SCRIPT_REL"
    run bash -n "$REPO_DIR/$SCRIPT_REL"
    assert_success
}

@test "statusline script renders model and 5h usage bar" {
    command -v jq &>/dev/null || skip "jq not installed"
    run bash -c "echo '{\"cwd\":\"/tmp\",\"model\":{\"display_name\":\"Opus\"},\"rate_limits\":{\"five_hour\":{\"used_percentage\":42}}}' | COLUMNS=120 bash '$REPO_DIR/$SCRIPT_REL' 2>&1"
    assert_success
    assert_output --partial "Opus"
    assert_output --partial "5h ████▒▒▒▒▒▒ 42%"
    refute_output --partial "/dev/tty"
}

@test "statusline script hides 5h pill when rate_limits is missing" {
    command -v jq &>/dev/null || skip "jq not installed"
    run bash -c "echo '{\"cwd\":\"/tmp\",\"model\":{\"display_name\":\"Opus\"}}' | bash '$REPO_DIR/$SCRIPT_REL' 2>&1"
    assert_success
    assert_output --partial "Opus"
    refute_output --partial "5h"
}

# ═══════════════════════════════════════════════════════
# setup_claude_statusline
# ═══════════════════════════════════════════════════════

@test "setup_claude_statusline does nothing when the feature is off" {
    INSTALL_CLAUDE_STATUSLINE=false
    run setup_claude_statusline
    assert_success
    assert_file_not_exists "$HOME/.claude/statusline-command.sh"
}

@test "setup_claude_statusline creates settings.json when missing" {
    command -v jq &>/dev/null || skip "jq not installed"
    run setup_claude_statusline
    assert_success
    assert_file_executable "$HOME/.claude/statusline-command.sh"
    run jq -r '.statusLine.command' "$HOME/.claude/settings.json"
    assert_output "bash $HOME/.claude/statusline-command.sh"
}

@test "setup_claude_statusline keeps other settings and backs up the old file" {
    command -v jq &>/dev/null || skip "jq not installed"
    mkdir -p "$HOME/.claude"
    echo '{"theme":"dark","statusLine":{"type":"command","command":"old"}}' > "$HOME/.claude/settings.json"

    run setup_claude_statusline
    assert_success
    run jq -r '.theme + " " + .statusLine.command' "$HOME/.claude/settings.json"
    assert_output "dark bash $HOME/.claude/statusline-command.sh"
    run bash -c "ls '$CONFIG_DEST/backups'/claude-settings.json.bak.*"
    assert_success
}

@test "setup_claude_statusline leaves invalid settings.json untouched" {
    command -v jq &>/dev/null || skip "jq not installed"
    mkdir -p "$HOME/.claude"
    echo 'not json' > "$HOME/.claude/settings.json"

    run setup_claude_statusline
    assert_failure
    run cat "$HOME/.claude/settings.json"
    assert_output "not json"
}
