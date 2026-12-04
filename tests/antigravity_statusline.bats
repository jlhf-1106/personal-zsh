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
    INSTALL_ANTIGRAVITY_STATUSLINE=true
}

teardown() {
    rm -rf "$MOCK_BIN_DIR" "$HOME" "$BATS_TMPDIR/home" "$BATS_TMPDIR/home with space"
}

SCRIPT_REL="config/antigravity/statusline.sh"

# ═══════════════════════════════════════════════════════
# Script
# ═══════════════════════════════════════════════════════

@test "antigravity statusline script exists and has valid bash syntax" {
    assert_file_exists "$REPO_DIR/$SCRIPT_REL"
    run bash -n "$REPO_DIR/$SCRIPT_REL"
    assert_success
}

# run_statusline <json>: feed the JSON to the script (env such as COLUMNS/HOME/LC_ALL is inherited)
run_statusline() {
    run bash -c 'printf "%s" "$1" | bash "$2"' _ "$1" "$REPO_DIR/$SCRIPT_REL"
}

quota_json() { # <remaining_fraction>
    printf '{"cwd":"/tmp","model":{"display_name":"Gemini 4 Argon (Medium)","effort":"medium"},"quota":{"gemini-weekly":{"remaining_fraction":%s,"reset_in_seconds":3600}},"terminal_width":120}' "$1"
}

@test "antigravity statusline renders quota bar, cleaned model name, and effort in order" {
    command -v jq &>/dev/null || skip "jq not installed"
    local e=$'\033'
    run_statusline "$(quota_json 0.58)"
    assert_success
    assert_output --partial "48;2;221;155;27m${e}[38;2;255;255;255m wk ████▒▒▒▒▒▒ 42% "
    assert_output --partial "48;2;235;106;29m${e}[38;2;255;255;255m Gemini 4 Argon "
    assert_output --partial "48;2;194;33;68m${e}[38;2;255;255;255m medium "
    refute_output --partial "(Medium)"
    assert_output --regexp "wk .*Gemini 4 Argon .*medium "
}

@test "antigravity statusline keeps model display_name intact and hides effort pill when effort is absent" {
    command -v jq &>/dev/null || skip "jq not installed"
    run_statusline '{"cwd":"/tmp","model":{"display_name":"Gemini 4 Argon (Medium)"},"quota":{"gemini-weekly":{"remaining_fraction":0.88}},"terminal_width":120}'
    assert_success
    assert_output --partial " Gemini 4 Argon (Medium) "
    refute_output --partial "48;2;194;33;68m"
}

@test "antigravity statusline prefers 5h bucket over weekly, matches model family, and skips disabled buckets" {
    command -v jq &>/dev/null || skip "jq not installed"
    run_statusline '{"cwd":"/tmp","model":{"display_name":"Gemini 4 Neon (High)","effort":"high"},"quota":{"gemini-weekly":{"remaining_fraction":0.9},"gemini-5h":{"remaining_fraction":0.75},"claude-5h":{"remaining_fraction":0.1}},"terminal_width":120}'
    assert_success
    assert_output --partial "5h ███▒▒▒▒▒▒▒ 25%"

    run_statusline '{"cwd":"/tmp","model":{"display_name":"Gemini 4 Neon (High)","effort":"high"},"quota":{"gemini-5h":{"remaining_fraction":0.2,"disabled":true},"gemini-weekly":{"remaining_fraction":0.8}},"terminal_width":120}'
    assert_success
    assert_output --partial "wk ██▒▒▒▒▒▒▒▒ 20%"
}

@test "antigravity statusline hides only segments whose fields have unexpected shapes" {
    command -v jq &>/dev/null || skip "jq not installed"
    run_statusline '{"cwd":"/tmp","model":null,"workspace":"x","terminal_width":"wide","quota":"bad"}'
    assert_success
    assert_output --partial " /tmp "
    assert_output --partial "qt ▒▒▒▒▒▒▒▒▒▒ --%"
    refute_output --partial "48;2;235;106;29m"
    refute_output --partial "48;2;194;33;68m"
}

@test "antigravity statusline does not touch /dev/tty errors when no width is available" {
    command -v jq &>/dev/null || skip "jq not installed"
    unset COLUMNS
    run_statusline '{"cwd":"/tmp","model":{"display_name":"Gemini 4 Neon"}}'
    assert_success
    assert_output --partial "Gemini 4 Neon"
    refute_output --partial "/dev/tty"
    refute_output --partial "Device not configured"
}

@test "antigravity statusline rounds and clamps quota used percentage" {
    command -v jq &>/dev/null || skip "jq not installed"
    local pair
    for pair in "0.572:43" "0.996:0" "-0.5:100" "1.2:0"; do
        run_statusline "$(quota_json "${pair%%:*}")"
        assert_success
        assert_output --partial " ${pair##*:}%"
    done
}

@test "antigravity statusline ignores non-numeric remaining_fraction" {
    command -v jq &>/dev/null || skip "jq not installed"
    run_statusline "$(quota_json '"abc"')"
    assert_success
    assert_output --partial "Gemini 4 Argon"
    assert_output --partial "qt ▒▒▒▒▒▒▒▒▒▒ --%"
}

@test "antigravity statusline rounds quota under a comma-decimal locale" {
    command -v jq &>/dev/null || skip "jq not installed"
    locale -a | grep -qiE '^de_DE\.utf-?8$' || skip "de_DE.UTF-8 locale not installed"
    LC_ALL=de_DE.UTF-8 run_statusline "$(quota_json 0.572)"
    assert_success
    assert_output --partial " 43%"
    refute_output --partial "printf"
}

@test "antigravity statusline takes its glyphs from starship.toml" {
    command -v jq &>/dev/null || skip "jq not installed"
    local arrow=$'\xee\x82\xb0'    # U+E0B0, defined in starship.toml
    run_statusline "$(quota_json 0.58)"
    assert_success
    refute_output --partial "$arrow"

    mkdir -p "$HOME/.config"
    cp "$REPO_DIR/config/starship.toml" "$HOME/.config/starship.toml"
    run_statusline "$(quota_json 0.58)"
    assert_success
    assert_output --partial "$arrow"
}

@test "antigravity statusline shows an empty placeholder when quota is missing and nothing is cached" {
    command -v jq &>/dev/null || skip "jq not installed"
    run_statusline '{"cwd":"/tmp","model":{"display_name":"Gemini 4 Argon"},"terminal_width":120}'
    assert_success
    assert_output --partial "Gemini 4 Argon"
    assert_output --partial "qt ▒▒▒▒▒▒▒▒▒▒ --%"
}

@test "antigravity statusline reuses cached quota until its window resets" {
    command -v jq &>/dev/null || skip "jq not installed"
    local no_quota='{"cwd":"/tmp","model":{"display_name":"Gemini 4 Argon"},"terminal_width":120}'
    run_statusline "$(quota_json 0.58)"
    assert_output --partial "wk ████▒▒▒▒▒▒ 42%"

    run_statusline "$no_quota"
    assert_output --partial "wk ████▒▒▒▒▒▒ 42%"

    printf 'gemini wk 42 %s' $(( $(date +%s) - 10 )) > "$HOME/.cache/antigravity-statusline/quota"
    run_statusline "$no_quota"
    assert_output --partial "qt ▒▒▒▒▒▒▒▒▒▒ --%"
}

@test "antigravity statusline scopes cached quota by model family" {
    command -v jq &>/dev/null || skip "jq not installed"
    run_statusline "$(quota_json 0.58)"
    assert_output --partial "wk ████▒▒▒▒▒▒ 42%"

    run_statusline '{"cwd":"/tmp","model":{"display_name":"Claude Sonnet"},"terminal_width":120}'
    assert_success
    assert_output --partial "qt ▒▒▒▒▒▒▒▒▒▒ --%"

    run_statusline '{"cwd":"/tmp","model":{"display_name":"Gemini 4 Argon"},"terminal_width":120}'
    assert_success
    assert_output --partial "wk ████▒▒▒▒▒▒ 42%"
}

@test "antigravity statusline skips rewriting quota cache when unchanged" {
    command -v jq &>/dev/null || skip "jq not installed"
    local payload='{"cwd":"/tmp","model":{"display_name":"Gemini 4 Argon"},"quota":{"gemini-weekly":{"remaining_fraction":0.58,"reset_time":"2099-01-01T00:00:00Z"}},"terminal_width":120}'
    run_statusline "$payload"
    assert_success

    touch -t 202001010000 "$HOME/.cache/antigravity-statusline/quota"
    run_statusline "$payload"
    assert_success
    [ -n "$(find "$HOME/.cache/antigravity-statusline/quota" -mmin +60 2>/dev/null)" ]
}

# ═══════════════════════════════════════════════════════
# setup_antigravity_statusline
# ═══════════════════════════════════════════════════════

@test "setup_antigravity_statusline does nothing when the feature is off" {
    INSTALL_ANTIGRAVITY_STATUSLINE=false
    run setup_antigravity_statusline
    assert_success
    assert_file_not_exists "$HOME/.gemini/antigravity-cli/statusline.sh"
}

@test "setup_antigravity_statusline creates settings.json with 600 permissions when missing" {
    command -v jq &>/dev/null || skip "jq not installed"
    run setup_antigravity_statusline
    assert_success
    assert_file_executable "$HOME/.gemini/antigravity-cli/statusline.sh"
    assert_file_permission 600 "$HOME/.gemini/antigravity-cli/settings.json"
    run jq -r '.statusLine.command' "$HOME/.gemini/antigravity-cli/settings.json"
    assert_output "bash \"$HOME/.gemini/antigravity-cli/statusline.sh\""
}

@test "setup_antigravity_statusline keeps other settings and statusLine options and backs up the old file" {
    command -v jq &>/dev/null || skip "jq not installed"
    mkdir -p "$HOME/.gemini/antigravity-cli"
    echo '{"theme":"dark","statusLine":{"type":"command","command":"old","padding":1,"stack_with_default":true}}' > "$HOME/.gemini/antigravity-cli/settings.json"

    run setup_antigravity_statusline
    assert_success
    assert_file_permission 600 "$HOME/.gemini/antigravity-cli/settings.json"
    run jq -r '[.theme, (.statusLine.padding|tostring), (.statusLine.stack_with_default|tostring), .statusLine.command] | join("|")' "$HOME/.gemini/antigravity-cli/settings.json"
    assert_output "dark|1|true|bash \"$HOME/.gemini/antigravity-cli/statusline.sh\""
    run bash -c "ls '$CONFIG_DEST/backups'/antigravity-settings.json.bak.*"
    assert_success
}

@test "setup_antigravity_statusline leaves invalid settings.json untouched" {
    command -v jq &>/dev/null || skip "jq not installed"
    mkdir -p "$HOME/.gemini/antigravity-cli"
    echo 'not json' > "$HOME/.gemini/antigravity-cli/settings.json"

    run setup_antigravity_statusline
    assert_failure
    run cat "$HOME/.gemini/antigravity-cli/settings.json"
    assert_output "not json"
}

@test "setup_antigravity_statusline writes a command that still works when HOME contains spaces" {
    command -v jq &>/dev/null || skip "jq not installed"
    export HOME="$BATS_TMPDIR/home with space"
    export CONFIG_DEST="$HOME/.zsh_config"
    mkdir -p "$HOME"

    run setup_antigravity_statusline
    assert_success

    local cmd
    cmd=$(jq -r '.statusLine.command' "$HOME/.gemini/antigravity-cli/settings.json")
    assert_equal "$cmd" "bash \"$HOME/.gemini/antigravity-cli/statusline.sh\""

    run bash -c "printf '%s' '{\"cwd\":\"/tmp\",\"model\":{\"display_name\":\"Gemini 4 Neon\"},\"terminal_width\":120}' | $cmd"
    assert_success
    assert_output --partial "Gemini 4 Neon"
}
