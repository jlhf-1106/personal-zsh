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
    rm -rf "$MOCK_BIN_DIR" "$HOME" "$BATS_TMPDIR/home" "$BATS_TMPDIR/home with space"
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

# run_statusline <json>: feed the JSON to the script (env such as COLUMNS/HOME/LC_ALL is inherited)
run_statusline() {
    run bash -c 'printf "%s" "$1" | bash "$2"' _ "$1" "$REPO_DIR/$SCRIPT_REL"
}

usage_json() { # <percentage>
    printf '{"cwd":"/tmp","model":{"display_name":"Opus"},"rate_limits":{"five_hour":{"used_percentage":%s}}}' "$1"
}

@test "statusline script renders model and 5h usage bar" {
    command -v jq &>/dev/null || skip "jq not installed"
    COLUMNS=120 run_statusline "$(usage_json 42)"
    assert_success
    assert_output --partial "Opus"
    assert_output --partial "5h ████▒▒▒▒▒▒ 42%"
}

@test "statusline script shows 5h usage (yellow), model (orange) and effort (red) in that order" {
    command -v jq &>/dev/null || skip "jq not installed"
    local e=$'\033'
    COLUMNS=120 run_statusline '{"cwd":"/tmp","model":{"display_name":"Opus"},"effort":{"level":"xhigh"},"rate_limits":{"five_hour":{"used_percentage":42}}}'
    assert_success
    assert_output --partial "48;2;221;155;27m${e}[38;2;255;255;255m 5h "
    assert_output --partial "48;2;235;106;29m${e}[38;2;255;255;255m Opus "
    assert_output --partial "48;2;194;33;68m${e}[38;2;255;255;255m xhigh "
    assert_output --regexp "5h .*Opus .*xhigh "
}

@test "statusline script accepts effort as a plain string" {
    command -v jq &>/dev/null || skip "jq not installed"
    COLUMNS=120 run_statusline '{"cwd":"/tmp","model":{"display_name":"Opus"},"effort":"high","rate_limits":{"five_hour":{"used_percentage":42}}}'
    assert_success
    assert_output --partial "5h "
    assert_output --partial "Opus"
    assert_output --partial "48;2;194;33;68m${e:-$'\033'}[38;2;255;255;255m high "
}

@test "statusline script hides only the segment whose field has an unexpected shape" {
    command -v jq &>/dev/null || skip "jq not installed"
    COLUMNS=120 run_statusline '{"cwd":"/tmp","model":"Opus","workspace":"x","terminal":"x","effort":{"level":"xhigh"},"rate_limits":{"five_hour":"x"}}'
    assert_success
    assert_output --partial " /tmp "
    assert_output --partial " xhigh "
    assert_output --partial "5h ▒▒▒▒▒▒▒▒▒▒ --%"
}

@test "statusline script hides the effort pill when the payload has no effort" {
    command -v jq &>/dev/null || skip "jq not installed"
    COLUMNS=120 run_statusline "$(usage_json 42)"
    assert_success
    assert_output --partial "Opus"
    refute_output --partial "48;2;194;33;68m"
}

@test "statusline script does not touch /dev/tty errors when no width is available" {
    command -v jq &>/dev/null || skip "jq not installed"
    unset COLUMNS
    run_statusline "$(usage_json 42)"
    assert_success
    assert_output --partial "Opus"
    refute_output --partial "/dev/tty"
    refute_output --partial "Device not configured"
}

@test "statusline script rounds and clamps the 5h usage" {
    command -v jq &>/dev/null || skip "jq not installed"
    local pair
    for pair in "42.8:43" "0.4:0" "250:100" "-5:0"; do
        COLUMNS=120 run_statusline "$(usage_json "${pair%%:*}")"
        assert_success
        assert_output --partial " ${pair##*:}%"
    done
}

@test "statusline script ignores a non-numeric 5h usage" {
    command -v jq &>/dev/null || skip "jq not installed"
    run_statusline "$(usage_json '"abc"')"
    assert_success
    assert_output --partial "Opus"
    assert_output --partial "5h ▒▒▒▒▒▒▒▒▒▒ --%"
}

@test "statusline script rounds the 5h usage under a comma-decimal locale" {
    command -v jq &>/dev/null || skip "jq not installed"
    locale -a | grep -qiE '^de_DE\.utf-?8$' || skip "de_DE.UTF-8 locale not installed"
    LC_ALL=de_DE.UTF-8 COLUMNS=120 run_statusline "$(usage_json 42.8)"
    assert_success
    assert_output --partial " 43%"
    refute_output --partial "printf"
}

@test "statusline script takes its glyphs from starship.toml" {
    command -v jq &>/dev/null || skip "jq not installed"
    local arrow=$'\xee\x82\xb0'    # U+E0B0, defined in starship.toml
    COLUMNS=120 run_statusline "$(usage_json 42)"
    assert_success
    refute_output --partial "$arrow"

    mkdir -p "$HOME/.config"
    cp "$REPO_DIR/config/starship.toml" "$HOME/.config/starship.toml"
    COLUMNS=120 run_statusline "$(usage_json 42)"
    assert_success
    assert_output --partial "$arrow"
}

@test "statusline script shortens deep paths in a repo directly under HOME without a ~/ prefix" {
    command -v jq &>/dev/null || skip "jq not installed"
    command -v git &>/dev/null || skip "git not installed"
    mkdir -p "$HOME"
    export HOME="$(cd "$HOME" && pwd -P)"   # git reports real paths; /var -> /private/var on macOS
    mkdir -p "$HOME/myrepo/a/b/c"
    git init -q "$HOME/myrepo"

    COLUMNS=120 run_statusline '{"cwd":"'"$HOME"'/myrepo/a/b/c","model":{"display_name":"Opus"}}'
    assert_success
    assert_output --partial " …/a/b/c "
    refute_output --partial "~/…"

    COLUMNS=120 run_statusline '{"cwd":"'"$HOME"'/myrepo/a","model":{"display_name":"Opus"}}'
    assert_output --partial " ~/myrepo/a "
}

@test "statusline script shows an empty 5h placeholder when rate_limits is missing and nothing is cached" {
    command -v jq &>/dev/null || skip "jq not installed"
    run bash -c "echo '{\"cwd\":\"/tmp\",\"model\":{\"display_name\":\"Opus\"}}' | bash '$REPO_DIR/$SCRIPT_REL' 2>&1"
    assert_success
    assert_output --partial "Opus"
    assert_output --partial "5h ▒▒▒▒▒▒▒▒▒▒ --%"
}

@test "statusline script reuses the cached 5h usage until its window resets" {
    command -v jq &>/dev/null || skip "jq not installed"
    local json='{"cwd":"/tmp","model":{"display_name":"Opus"}}'
    local future=$(( $(date +%s) + 3600 ))
    COLUMNS=120 run_statusline '{"cwd":"/tmp","model":{"display_name":"Opus"},"rate_limits":{"five_hour":{"used_percentage":42,"resets_at":'"$future"'}}}'
    assert_output --partial "5h ████▒▒▒▒▒▒ 42%"
    COLUMNS=120 run_statusline "$json"
    assert_output --partial "5h ████▒▒▒▒▒▒ 42%"
    printf '42 %s' $(( $(date +%s) - 10 )) > "$HOME/.cache/claude-statusline/five"
    COLUMNS=120 run_statusline "$json"
    assert_output --partial "5h ▒▒▒▒▒▒▒▒▒▒ --%"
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
    assert_output "bash \"$HOME/.claude/statusline-command.sh\""
}

@test "setup_claude_statusline keeps other settings and backs up the old file" {
    command -v jq &>/dev/null || skip "jq not installed"
    mkdir -p "$HOME/.claude"
    echo '{"theme":"dark","statusLine":{"type":"command","command":"old","padding":1}}' > "$HOME/.claude/settings.json"

    run setup_claude_statusline
    assert_success
    run jq -r '.theme + "|" + (.statusLine.padding|tostring) + "|" + .statusLine.command' "$HOME/.claude/settings.json"
    assert_output "dark|1|bash \"$HOME/.claude/statusline-command.sh\""
    run bash -c "ls '$CONFIG_DEST/backups'/claude-settings.json.bak.*"
    assert_success
}

@test "setup_claude_statusline preserves 600 permissions on an existing settings.json" {
    command -v jq &>/dev/null || skip "jq not installed"
    mkdir -p "$HOME/.claude"
    echo '{"theme":"dark"}' > "$HOME/.claude/settings.json"
    chmod 600 "$HOME/.claude/settings.json"

    run setup_claude_statusline
    assert_success
    assert_file_permission 600 "$HOME/.claude/settings.json"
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

@test "setup_claude_statusline writes a command that still works when HOME contains spaces" {
    command -v jq &>/dev/null || skip "jq not installed"
    export HOME="$BATS_TMPDIR/home with space"
    export CONFIG_DEST="$HOME/.zsh_config"
    mkdir -p "$HOME"

    run setup_claude_statusline
    assert_success

    local cmd
    cmd=$(jq -r '.statusLine.command' "$HOME/.claude/settings.json")
    assert_equal "$cmd" "bash \"$HOME/.claude/statusline-command.sh\""

    run bash -c "printf '%s' '{\"cwd\":\"/tmp\",\"model\":{\"display_name\":\"Opus\"}}' | $cmd"
    assert_success
    assert_output --partial "Opus"
}
