#!/bin/bash
# Status line that mirrors the Starship Gruvbox Rainbow prompt.
# All Nerd Font glyphs (caps, separators, OS/branch/node/clock icons) are read at
# runtime from ~/.config/starship.toml, so they always match the prompt.
# Segments: os+user | directory | git branch+status | node | time, then model and 5h usage pills.
input=$(cat)
cwd=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // empty')
[ -z "$cwd" ] && cwd=$PWD
model=$(echo "$input" | jq -r '.model.display_name // empty')
five=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')

toml="$HOME/.config/starship.toml"

# ---- glyphs from starship.toml ----
# symbol = "G" inside a [section]
glyph_sym() { # $1 = section name, $2 = key
  [ -r "$toml" ] || return
  awk -F'"' -v sec="[$1]" -v key="$2" '
    $0 == sec { f = 1; next }
    /^\[/ { f = 0 }
    f && $1 ~ ("^" key " = ") { print $2; exit }' "$toml"
}
CAP_L=$(grep -m1 '^\[.*\](color_orange)' "$toml" 2>/dev/null | sed -e 's/^\[//' -e 's/\](color_orange).*//')
A1=$(grep -m1 '](bg:color_yellow fg:color_orange)' "$toml" 2>/dev/null | sed -e 's/^\[//' -e 's/\](bg:.*//')
A2=$(grep -m1 '](fg:color_yellow bg:color_aqua)' "$toml" 2>/dev/null | sed -e 's/^\[//' -e 's/\](fg:.*//')
A3=$(grep -m1 '](fg:color_aqua bg:color_blue)' "$toml" 2>/dev/null | sed -e 's/^\[//' -e 's/\](fg:.*//')
A4=$(grep -m1 '](fg:color_blue bg:color_bg3)' "$toml" 2>/dev/null | sed -e 's/^\[//' -e 's/\](fg:.*//')
A5=$(grep -m1 '](fg:color_bg3 bg:color_bg1)' "$toml" 2>/dev/null | sed -e 's/^\[//' -e 's/\](fg:.*//')
CAP_R=$(grep -m1 '^\[.*\](fg:color_bg1)' "$toml" 2>/dev/null | sed -e 's/^\[//' -e 's/\](fg:color_bg1).*//' -e 's/ *$//')

case "$(uname -s)" in
  Darwin) os_key=Macos ;;
  *) os_key=Linux ;;
esac
OS_SYM=$([ -r "$toml" ] && grep -m1 "^$os_key = " "$toml" | awk -F'"' '{print $2}')
GIT_SYM=$(glyph_sym git_branch symbol)
NODE_SYM=$(glyph_sym nodejs symbol)
TIME_SYM=$([ -r "$toml" ] && awk '/^\[time\]/{f=1;next} /^\[/{f=0} f && /^format/{print}' "$toml" \
  | sed -e 's/^format = .\[\[ *//' -e 's/ *\$time.*//')

# ---- palette (gruvbox_dark in starship.toml) ----
ESC=$'\033'
RESET="${ESC}[0m"
FG_fg0="${ESC}[38;2;255;255;255m"   # segment text: pure white (was gruvbox fg0 #fbf1c7)
FG_orange="${ESC}[38;2;220;92;8m";  BG_orange="${ESC}[48;2;220;92;8m"
FG_yellow="${ESC}[38;2;221;155;27m"; BG_yellow="${ESC}[48;2;221;155;27m"
FG_aqua="${ESC}[38;2;98;163;100m";  BG_aqua="${ESC}[48;2;98;163;100m"
FG_blue="${ESC}[38;2;64;138;141m";   BG_blue="${ESC}[48;2;64;138;141m"
FG_bg3="${ESC}[38;2;102;92;84m";     BG_bg3="${ESC}[48;2;102;92;84m"
FG_bg1="${ESC}[38;2;60;56;54m";      BG_bg1="${ESC}[48;2;60;56;54m"
FG_purple="${ESC}[38;2;177;98;134m"; BG_purple="${ESC}[48;2;177;98;134m"
FG_green="${ESC}[38;2;152;151;26m";  BG_green="${ESC}[48;2;152;151;26m"
FG_white="${ESC}[38;2;255;255;255m"   # pill text
FG_red="${ESC}[38;2;194;33;68m";     BG_red="${ESC}[48;2;194;33;68m"      # #c22144 pill: model
FG_pill_orange="${ESC}[38;2;235;106;29m"; BG_pill_orange="${ESC}[48;2;235;106;29m"   # #eb6a1d pill: 5h usage

# ---- directory (truncation_length = 3, truncation_symbol = "…/", truncate to repo) ----
root=$(git -C "$cwd" --no-optional-locks rev-parse --show-toplevel 2>/dev/null)

last3() { # keep the last 3 path components, prefix with "…/" when cut
  local IFS=/ a n
  read -ra a <<< "$1"
  n=${#a[@]}
  if [ "$n" -gt 3 ]; then
    printf '…/%s/%s/%s' "${a[n-3]}" "${a[n-2]}" "${a[n-1]}"
  else
    printf '%s' "$1"
  fi
}

dir_path=""
if [ -n "$root" ] && [ "$root" != "$HOME" ] && [ "$root" != "/" ] && { [ "$cwd" = "$root" ] || [ "${cwd#"$root"/}" != "$cwd" ]; }; then
  rel="${root##*/}${cwd#"$root"}"
  parent="${root%/*}"
  dir_path=$(last3 "$rel")
  if [ -n "$parent" ] && [ "$parent" != "$HOME" ] && [ "${dir_path#…/}" = "$dir_path" ]; then
    dir_path="…/$dir_path"
  elif [ "$parent" = "$HOME" ]; then
    dir_path="~/$dir_path"
  fi
elif [ "$cwd" = "$HOME" ]; then
  dir_path="~"
elif [ "${cwd#"$HOME"/}" != "$cwd" ]; then
  rel="${cwd#"$HOME"/}"
  t=$(last3 "$rel")
  if [ "$t" = "$rel" ]; then dir_path="~/$rel"; else dir_path="$t"; fi
else
  t=$(last3 "${cwd#/}")
  if [ "$t" = "${cwd#/}" ]; then dir_path="$cwd"; else dir_path="$t"; fi
fi

# ---- git branch + status ----
branch=""
gstatus=""
if [ -n "$root" ]; then
  branch=$(git -C "$cwd" --no-optional-locks symbolic-ref --short HEAD 2>/dev/null \
    || git -C "$cwd" --no-optional-locks rev-parse --short HEAD 2>/dev/null)
  st=$(git -C "$cwd" --no-optional-locks status --porcelain=v2 --branch 2>/dev/null)
  conf=0; del=0; ren=0; mod=0; stg=0; unt=0; ahead=0; behind=0
  while IFS= read -r l; do
    case "$l" in
      "# branch.ab "*) set -- $l; ahead=${3#+}; behind=${4#-} ;;
      "u "*) conf=1 ;;
      "1 "*|"2 "*)
        x=${l:2:1}; y=${l:3:1}
        { [ "$x" = D ] || [ "$y" = D ]; } && del=1
        [ "$x" = R ] && ren=1
        case "$y" in M|T) mod=1 ;; esac
        case "$x" in M|A|T|C) stg=1 ;; esac ;;
      "? "*) unt=1 ;;
    esac
  done <<< "$st"
  # starship git_status defaults, in starship's order
  [ "$conf" = 1 ] && gstatus+="="
  git -C "$cwd" --no-optional-locks rev-parse --verify -q refs/stash >/dev/null 2>&1 && gstatus+='$'
  [ "$del" = 1 ] && gstatus+="✘"
  [ "$ren" = 1 ] && gstatus+="»"
  [ "$mod" = 1 ] && gstatus+="!"
  [ "$stg" = 1 ] && gstatus+="+"
  [ "$unt" = 1 ] && gstatus+="?"
  if [ "$ahead" -gt 0 ] 2>/dev/null && [ "$behind" -gt 0 ] 2>/dev/null; then gstatus+="⇕"
  elif [ "$ahead" -gt 0 ] 2>/dev/null; then gstatus+="⇡"
  elif [ "$behind" -gt 0 ] 2>/dev/null; then gstatus+="⇣"
  fi
  [ -n "$gstatus" ] && gstatus="$gstatus "
fi

# ---- node (only when starship would show it; version cached 5 min) ----
node_ver=""
if [ -f "$cwd/package.json" ] || [ -f "$cwd/.node-version" ] || [ -f "$cwd/.nvmrc" ] \
   || [ -d "$cwd/node_modules" ] || compgen -G "$cwd/*.js" >/dev/null 2>&1 \
   || compgen -G "$cwd/*.mjs" >/dev/null 2>&1 || compgen -G "$cwd/*.cjs" >/dev/null 2>&1 \
   || compgen -G "$cwd/*.ts" >/dev/null 2>&1; then
  cache_dir="$HOME/.cache/claude-statusline"
  mkdir -p "$cache_dir" 2>/dev/null
  cache_file="$cache_dir/node-$(printf '%s' "$cwd" | tr '/ ' '__')"
  if [ -n "$(find "$cache_file" -mmin -5 2>/dev/null)" ]; then
    node_ver=$(cat "$cache_file")
  else
    node_ver=$(cd "$cwd" && node --version 2>/dev/null)
    [ -n "$node_ver" ] && printf '%s' "$node_ver" > "$cache_file"
  fi
fi

# ---- assemble ----
out=""
out+="${FG_orange}${CAP_L}${BG_orange}${FG_fg0}${OS_SYM} ${USER:-$(whoami)} "
out+="${FG_orange}${BG_yellow}${A1}${FG_fg0} ${dir_path} "
out+="${FG_yellow}${BG_aqua}${A2}${FG_fg0}"
[ -n "$branch" ] && out+=" ${GIT_SYM} ${branch} ${gstatus}"
out+="${FG_aqua}${BG_blue}${A3}${FG_fg0}"
[ -n "$node_ver" ] && out+=" ${NODE_SYM} ${node_ver} "
out+="${FG_blue}${BG_bg3}${A4}${FG_bg3}${BG_bg1}${A5}${FG_fg0} ${TIME_SYM} $(date +%H:%M) "
out+="${RESET}${FG_bg1}${CAP_R} ${RESET}"

# right-side group: 5h usage then model, joined Starship-style with left-pointing arrows
ARROW_L=$'\xee\x82\xb2'   # U+E0B2 powerline left arrow
segs=()   # "color|text" in left-to-right order
if [ -n "$five" ]; then
  pct=$(printf '%.0f' "$five"); [ "$pct" -gt 100 ] && pct=100
  filled=$(( (pct + 5) / 10 ))   # 10-cell bar, rounded
  bar=""
  for ((k = 0; k < 10; k++)); do
    if [ "$k" -lt "$filled" ]; then bar+=$'\xe2\x96\x88'; else bar+=$'\xe2\x96\x92'; fi   # █ / ▒
  done
  segs+=("pill_orange|5h ${bar} ${pct}%")
fi
[ -n "$model" ] && segs+=("red|$model")
right=""
for i in "${!segs[@]}"; do
  c="${segs[$i]%%|*}"; t="${segs[$i]#*|}"
  f="FG_$c"; b="BG_$c"
  if [ "$i" -eq 0 ]; then
    right+="${RESET}${!f}${CAP_L}"
  else
    right+="${!f}${ARROW_L}"
  fi
  right+="${!b}${FG_white} ${t} "
  last_f="$f"
done
[ -n "$right" ] && right+="${RESET}${!last_f}${CAP_R}${RESET}"

# ---- right-align the pills ----
# Count characters (not bytes) under a UTF-8 locale; every glyph counts as width 1.
case "$(locale charmap 2>/dev/null)" in
  UTF-8) ;;
  *) if [ "$(uname -s)" = Darwin ]; then export LC_ALL=en_US.UTF-8; else export LC_ALL=C.UTF-8; fi ;;
esac

# terminal width: statusline JSON, then $COLUMNS, then stty, then tput
cols=$(echo "$input" | jq -r '.terminal.width // .terminal_width // .width // .columns // empty' 2>/dev/null)
case "$cols" in ''|*[!0-9]*) cols="" ;; esac
[ -z "$cols" ] && cols="${COLUMNS:-}"
case "$cols" in ''|*[!0-9]*) cols="" ;; esac
if [ -z "$cols" ]; then
  cols=$(stty size 2>/dev/null </dev/tty | awk '{print $2}')
  case "$cols" in ''|*[!0-9]*) cols="" ;; esac
fi
if [ -z "$cols" ]; then
  cols=$(tput cols 2>/dev/null </dev/tty)
  case "$cols" in ''|*[!0-9]*) cols="" ;; esac
fi

strip_ansi() { printf '%s' "$1" | sed "s/${ESC}\[[0-9;]*m//g"; }
left_plain=$(strip_ansi "$out")
right_plain=$(strip_ansi "$right")

if [ -n "$right" ] && [ -n "$cols" ] && [ "$cols" -gt 0 ]; then
  pad=$(( cols - ${#left_plain} - ${#right_plain} - ${STATUSLINE_MARGIN:-6} ))   # right margin: Claude Code pads/truncates the line
  if [ "$pad" -ge 1 ]; then
    printf '%s%*s%s' "$out" "$pad" "" "$right"
    exit 0
  fi
fi

# fallback: left part, one space, then the pills
[ -n "$right" ] && out+="${right}"
printf '%s' "$out"
