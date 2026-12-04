#!/bin/bash

setup_starship() {
    echo "🚀 Setting up Starship prompt configuration..."
    local STARSHIP_CONFIG_DIR="$HOME/.config"
    mkdir -p "$STARSHIP_CONFIG_DIR"
    # Keep the user's own config, like generate_zshrc does with ~/.zshrc.
    if [ -e "$STARSHIP_CONFIG_DIR/starship.toml" ] && ! cmp -s "$REPO_DIR/config/starship.toml" "$STARSHIP_CONFIG_DIR/starship.toml"; then
        mkdir -p "$CONFIG_DEST/backups"
        mv "$STARSHIP_CONFIG_DIR/starship.toml" "$CONFIG_DEST/backups/starship.toml.bak.$(date +%Y%m%d_%H%M%S)"
    fi
    if cp "$REPO_DIR/config/starship.toml" "$STARSHIP_CONFIG_DIR/starship.toml"; then
        SUMMARY_SUCCESS+=("Starship Config (Gruvbox Rainbow)")
    else
        SUMMARY_FAILED+=("Starship Config (copy failed)")
    fi

    # Clean up deprecated legacy theme file if it exists
    local OLD_THEME="$ZSH_CUSTOM/themes/leonardo.zsh-theme"
    if [ -f "$OLD_THEME" ]; then
        echo "   🧹 Removing legacy theme: $OLD_THEME"
        rm -f "$OLD_THEME"
    fi
}

# Shared helper for CLI status line scripts (Claude Code, Antigravity CLI).
# Deploys the script and updates statusLine in settings.json, keeping other keys.
_setup_cli_statusline() {
    local LABEL="$1"
    local SRC="$2"
    local SCRIPT="$3"
    local SETTINGS="$4"
    local BACKUP_PREFIX="$5"
    local SETTINGS_MODE="${6:-}"
    mkdir -p "${SCRIPT%/*}"

    if ! cp "$SRC" "$SCRIPT"; then
        SUMMARY_FAILED+=("$LABEL (copy failed)")
        return 1
    fi
    chmod +x "$SCRIPT"

    if ! command -v jq &> /dev/null; then
        log_warn "jq not found; add statusLine to $SETTINGS manually."
        SUMMARY_FAILED+=("$LABEL (jq missing, settings.json not updated)")
        return 1
    fi

    # jq reads the existing file, or starts from null (-n) when there is none.
    local JQ_IN=(-n)
    if [[ -s "$SETTINGS" ]]; then
        # Never rewrite a settings file we cannot parse.
        if ! jq -e 'type == "object"' "$SETTINGS" &> /dev/null; then
            log_warn "$SETTINGS is not a JSON object; left untouched."
            SUMMARY_FAILED+=("$LABEL (invalid settings.json)")
            return 1
        fi
        local BACKUP_DIR="$CONFIG_DEST/backups"
        mkdir -p "$BACKUP_DIR"
        cp -p "$SETTINGS" "$BACKUP_DIR/${BACKUP_PREFIX}.bak.$(date +%Y%m%d_%H%M%S)"
        JQ_IN=("$SETTINGS")
    fi

    # The command goes through a shell, so quote the path ($HOME may contain spaces).
    # Keep existing statusLine object keys (e.g. padding, stack_with_default) when present.
    # Enforce target mode or preserve existing permissions on $TMP before mv so there is no readable window.
    local TMP="$SETTINGS.tmp.$$"
    local PREP_OK=true
    if [ -n "$SETTINGS_MODE" ]; then
        (umask 077 && : > "$TMP") && chmod "$SETTINGS_MODE" "$TMP" || PREP_OK=false
    elif [ -f "$SETTINGS" ]; then
        cp -p "$SETTINGS" "$TMP" || PREP_OK=false
    fi
    if [ "$PREP_OK" = true ] && jq --arg cmd "bash \"$SCRIPT\"" \
        '.statusLine = ((.statusLine | if type == "object" then . else {} end) + {type: "command", command: $cmd})' \
        "${JQ_IN[@]}" > "$TMP" && mv "$TMP" "$SETTINGS"; then
        SUMMARY_SUCCESS+=("$LABEL")
    else
        rm -f "$TMP"
        SUMMARY_FAILED+=("$LABEL (settings.json update failed)")
        return 1
    fi
}

# Claude Code status line: deploys the script to ~/.claude and points
# statusLine in ~/.claude/settings.json at it, keeping every other setting.
setup_claude_statusline() {
    [ "$INSTALL_CLAUDE_STATUSLINE" = true ] || return 0
    echo "🤖 Setting up Claude Code status line..."
    _setup_cli_statusline \
        "Claude Code Status Line" \
        "$REPO_DIR/config/claude/statusline-command.sh" \
        "$HOME/.claude/statusline-command.sh" \
        "$HOME/.claude/settings.json" \
        "claude-settings.json"
}

# Antigravity CLI status line: deploys the script to ~/.gemini/antigravity-cli and
# points statusLine in ~/.gemini/antigravity-cli/settings.json at it (0600).
setup_antigravity_statusline() {
    [ "$INSTALL_ANTIGRAVITY_STATUSLINE" = true ] || return 0
    echo "🚀 Setting up Antigravity CLI status line..."
    _setup_cli_statusline \
        "Antigravity CLI Status Line" \
        "$REPO_DIR/config/antigravity/statusline.sh" \
        "$HOME/.gemini/antigravity-cli/statusline.sh" \
        "$HOME/.gemini/antigravity-cli/settings.json" \
        "antigravity-settings.json" \
        "600"
}

copy_modular_configs() {
    echo "⚙️  Copying selected configurations..."
    # Remove old config files only: backups/ must survive a reinstall.
    # scripts/ held the old auto PATH migration; drop it on upgrade.
    mkdir -p "$CONFIG_DEST"
    rm -rf "$CONFIG_DEST"/*.zsh "$CONFIG_DEST/scripts"
    for file_name in $SELECTED_CONFIG_FILES; do
        if [ -f "$REPO_DIR/config/core/$file_name" ]; then
            cp "$REPO_DIR/config/core/$file_name" "$CONFIG_DEST/"
        elif [ -f "$REPO_DIR/config/plugins/$file_name" ]; then
            cp "$REPO_DIR/config/plugins/$file_name" "$CONFIG_DEST/"
        fi
    done
}

generate_zshrc() {
    echo "📝 Generating .zshrc..."
    local BACKUP_DIR="$CONFIG_DEST/backups"
    mkdir -p "$BACKUP_DIR"
    # Move symlinks too: cp would write through the link into its target.
    if [ -e "$HOME/.zshrc" ] || [ -L "$HOME/.zshrc" ]; then
        local TIMESTAMP=$(date +%Y%m%d_%H%M%S)
        mv "$HOME/.zshrc" "$BACKUP_DIR/.zshrc.bak.$TIMESTAMP"
    fi
    cp "$REPO_DIR/zshrc.template" "$HOME/.zshrc"

    local PLUGIN_LIST=$(echo $SELECTED_OMZ_PLUGINS | xargs)
    sed_inplace "s/_DYNAMIC_PLUGINS_/$PLUGIN_LIST/g" "$HOME/.zshrc"
}

setup_local_config() {
    echo "🔐 Setting up local configuration for secrets..."
    local LOCAL_ZSHRC="$HOME/.zshrc.local"
    if [ ! -f "$LOCAL_ZSHRC" ]; then
        cat << 'EOF' > "$LOCAL_ZSHRC"
# ~/.zshrc.local
# This file is for your private/local configuration.
# Use it to store API keys, tokens, and sensitive environment variables.
#
# IMPORTANT: This file is NOT tracked by git and is sourced at the end of ~/.zshrc.
# It will NOT be overwritten by the installer.

# Example:
# export OPENAI_API_KEY="sk-..."
# export GITHUB_TOKEN="ghp_..."
EOF
        chmod 600 "$LOCAL_ZSHRC"
        echo "   ✅ Created $LOCAL_ZSHRC with safe permissions (600)."
        echo "   💡 Use this file to store your API_KEYs and sensitive data safely."
    else
        echo "   ℹ️  $LOCAL_ZSHRC already exists. Keeping your existing secrets safe."
    fi
}

install_fonts() {
    local FONT_DIR
    if [ "$IS_MACOS" = true ]; then
        FONT_DIR="$HOME/Library/Fonts"
    else
        FONT_DIR="$HOME/.local/share/fonts"
    fi

    # WSL: the Windows terminal draws the text, so it only sees Windows fonts.
    if grep -qi microsoft /proc/version 2>/dev/null; then
        log_warn "WSL: install the Nerd Font on Windows and select it in your terminal profile (see README)."
        SUMMARY_FAILED+=("Nerd Fonts on Windows (WSL: install $REPO_DIR/icons-font/NerdFontsSymbolsOnly.zip on Windows)")
    fi

    if [ -f "$FONT_DIR/SymbolsNerdFont-Regular.ttf" ]; then
        log_info "Nerd Fonts are already installed."
        SUMMARY_SUCCESS+=("Nerd Fonts")
        return
    fi

    echo "🔡 Installing fonts..."
    local FONT_ZIP="$REPO_DIR/icons-font/NerdFontsSymbolsOnly.zip"
    if [ -f "$FONT_ZIP" ]; then
        local TEMP_FONT_DIR=$(mktemp -d)
        if unzip -q "$FONT_ZIP" -d "$TEMP_FONT_DIR"; then
            mkdir -p "$FONT_DIR"
            cp "$TEMP_FONT_DIR"/*.ttf "$FONT_DIR/"
            if [ "$IS_MACOS" = false ]; then
                fc-cache -f "$FONT_DIR"
            fi
            SUMMARY_SUCCESS+=("Nerd Fonts")
        else
            SUMMARY_FAILED+=("Nerd Fonts (unzip failed)")
        fi
        rm -rf "$TEMP_FONT_DIR"
    else
        log_warn "Font archive not found at $FONT_ZIP"
        SUMMARY_FAILED+=("Nerd Fonts (archive not found)")
    fi
}

