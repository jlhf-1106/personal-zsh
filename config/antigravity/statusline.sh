#!/bin/bash
# Status line for Antigravity CLI (agy) that mirrors the Starship Gruvbox Rainbow prompt.
# All Nerd Font glyphs (caps, separators, OS/branch/node/clock icons) are read at
# runtime from ~/.config/starship.toml, so they always match the prompt.
# Segments: os+user | directory | git branch+status | node | time, then quota, model and effort pills.
# shortcut: Starship segments and right-alignment are duplicated from config/claude/statusline-command.sh to keep single-file deploys; extract a shared helper when a third CLI status line is added or both diverge.
SEP=$'\x1f'

# One jq call: cwd, model (trailing "(Effort)" stripped when model.effort is present),
# active quota bucket label + used% (rounded, clamped to 0..100 in jq so it never depends on
# the locale's decimal separator), terminal width, effort level, quota reset epoch and model family.
# Fields are joined with SEP (never whitespace).
IFS=$SEP read -r cwd model q_label q_pct cols effort q_reset q_fam < <(jq -r '
  def qrank:
    (.key | ascii_downcase) as $k |
    [ (if ($k | test("5h")) then 0
       elif ($k | test("daily|24h|1d")) then 1
       elif ($k | test("weekly|7d|wk")) then 2
       else 3 end),
      ((.value.reset_in_seconds? | tonumber?) // 999999999),
      .key ];
  def qlabel:
    (. | ascii_downcase) as $k |
    if ($k | test("5h")) then "5h"
    elif ($k | test("weekly|7d|wk")) then "wk"
    elif ($k | test("daily|24h|1d")) then "1d"
    else
      (split("-") | last) as $s |
      if (($s | length) > 0 and ($s | length) <= 4) then $s else "qt" end
    end;
  ((.model?.effort? | strings) // "") as $eff |
  ((.model?.display_name? | strings) // "") as $raw_model |
  (if ($eff != "" and $raw_model != "" and ($eff | test("^[A-Za-z0-9_ -]+$")))
   then ($raw_model | sub("\\s*\\(" + $eff + "\\)$"; ""; "i"))
   else $raw_model end) as $model |
  ($raw_model | ascii_downcase) as $ml |
  (if ($ml | test("claude")) then "claude"
   elif ($ml | test("gemini")) then "gemini"
   else "any" end) as $fam |
  ((.quota? | objects | to_entries
    | map(select((.value | type == "object")
                 and ((.value.disabled? // false) | not)
                 and (((.value.remaining_fraction? | tonumber?) // null) != null)))) // []) as $qall |
  (if $fam != "any" then ($qall | map(select(.key | ascii_downcase | test($fam)))) else [] end) as $qfam |
  ((if ($qfam | length) > 0 then $qfam else $qall end) | sort_by(qrank) | first) as $q |
  [ ((.workspace?.current_dir? | strings) // (.cwd? | strings) // ""),
    $model,
    (if $q != null then ($q.key | qlabel) else "" end),
    (if $q != null then
      ((1 - ($q.value.remaining_fraction | tonumber)) * 100 | round
       | if . > 100 then 100 elif . < 0 then 0 else . end | tostring)
     else "" end),
    ((.terminal_width? // .terminal?.width? // .width? // .columns? // "") | tostring),
    $eff,
    (if $q != null then
      (((if (($q.value.reset_time? | type) == "string")
         then ($q.value.reset_time | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601? | floor | tostring)
         else empty end) //
        (if (($q.value.reset_in_seconds? | tonumber?) // 0) > 0
         then ((now + ($q.value.reset_in_seconds | tonumber)) | floor | tostring)
         else empty end)) // "")
     else "" end),
    $fam
  ] | join("\u001f")' 2>/dev/null)
[ -z "$cwd" ] && cwd=$PWD

toml="$HOME/.config/starship.toml"
case "$OSTYPE" in darwin*) os_key=Macos ;; *) os_key=Linux ;; esac

# ---- glyphs from starship.toml (one awk pass) ----
CAP_L=; A1=; A2=; A3=; A4=; A5=; CAP_R=; OS_SYM=; GIT_SYM=; NODE_SYM=; TIME_SYM=
if [ -r "$toml" ]; then
  IFS=$SEP read -r CAP_L A1 A2 A3 A4 A5 CAP_R OS_SYM GIT_SYM NODE_SYM TIME_SYM < <(awk -v os_key="$os_key" '
    # text before `marker`, minus the leading "[" of a format-string segment; sets hit
    function cut(line, marker, bracket,   i) {
      hit = 0; i = index(line, marker)
      if (!i || (bracket && substr(line, 1, 1) != "[")) return ""
      hit = 1; line = substr(line, 1, i - 1); sub(/^\[/, "", line); return line
    }
    function quoted(line,   q) { split(line, q, "\""); return q[2] }
    /^\[/ { sec = ($0 == "[git_branch]") ? "g" : ($0 == "[nodejs]") ? "n" : ($0 == "[time]") ? "t" : "" }
    !d[1] { v = cut($0, "](color_orange)", 1);                    if (hit) { c[1] = v; d[1] = 1 } }
    !d[2] { v = cut($0, "](bg:color_yellow fg:color_orange)", 0); if (hit) { c[2] = v; d[2] = 1 } }
    !d[3] { v = cut($0, "](fg:color_yellow bg:color_aqua)", 0);   if (hit) { c[3] = v; d[3] = 1 } }
    !d[4] { v = cut($0, "](fg:color_aqua bg:color_blue)", 0);     if (hit) { c[4] = v; d[4] = 1 } }
    !d[5] { v = cut($0, "](fg:color_blue bg:color_bg3)", 0);      if (hit) { c[5] = v; d[5] = 1 } }
    !d[6] { v = cut($0, "](fg:color_bg3 bg:color_bg1)", 0);       if (hit) { c[6] = v; d[6] = 1 } }
    !d[7] { v = cut($0, "](fg:color_bg1)", 1);                    if (hit) { sub(/ +$/, "", v); c[7] = v; d[7] = 1 } }
    !d[8] && index($0, os_key " = ") == 1 { c[8] = quoted($0); d[8] = 1 }
    sec == "g" && !d[9]  && /^symbol = / { c[9]  = quoted($0); d[9] = 1 }
    sec == "n" && !d[10] && /^symbol = / { c[10] = quoted($0); d[10] = 1 }
    sec == "t" && !d[11] && /^format/ {
      v = $0; sub(/^format = .\[\[ */, "", v); sub(/ *\$time.*/, "", v); c[11] = v; d[11] = 1 }
    END { for (i = 1; i <= 11; i++) printf "%s%s", c[i], (i < 11 ? "\037" : "\n") }' "$toml")
fi

# ---- palette (gruvbox_dark in starship.toml) ----
ESC=$'\033'
RESET="${ESC}[0m"
FG_fg0="${ESC}[38;2;255;255;255m"   # text on every segment: pure white
FG_orange="${ESC}[38;2;220;92;8m";  BG_orange="${ESC}[48;2;220;92;8m"
FG_yellow="${ESC}[38;2;221;155;27m"; BG_yellow="${ESC}[48;2;221;155;27m"
FG_aqua="${ESC}[38;2;98;163;100m";  BG_aqua="${ESC}[48;2;98;163;100m"
FG_blue="${ESC}[38;2;64;138;141m";   BG_blue="${ESC}[48;2;64;138;141m"
FG_bg3="${ESC}[38;2;102;92;84m";     BG_bg3="${ESC}[48;2;102;92;84m"
FG_bg1="${ESC}[38;2;60;56;54m";      BG_bg1="${ESC}[48;2;60;56;54m"
FG_red="${ESC}[38;2;194;33;68m";     BG_red="${ESC}[48;2;194;33;68m"      # #c22144 pill: effort
FG_pill_orange="${ESC}[38;2;235;106;29m"; BG_pill_orange="${ESC}[48;2;235;106;29m"   # #eb6a1d pill: model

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
  elif [ "$parent" = "$HOME" ] && [ "${dir_path#…/}" = "$dir_path" ]; then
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
  st=$(git -C "$cwd" --no-optional-locks status --porcelain=v2 --branch 2>/dev/null)
  conf=0; del=0; ren=0; mod=0; stg=0; unt=0; ahead=0; behind=0
  while IFS= read -r l; do
    case "$l" in
      "# branch.head "*) branch=${l#"# branch.head "} ;;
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
  [ "$branch" = "(detached)" ] && branch=$(git -C "$cwd" --no-optional-locks rev-parse --short HEAD 2>/dev/null)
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
cache_dir="$HOME/.cache/antigravity-statusline"
node_ver=""
if [ -f "$cwd/package.json" ] || [ -f "$cwd/.node-version" ] || [ -f "$cwd/.nvmrc" ] \
   || [ -d "$cwd/node_modules" ] || compgen -G "$cwd/*.js" >/dev/null 2>&1 \
   || compgen -G "$cwd/*.mjs" >/dev/null 2>&1 || compgen -G "$cwd/*.cjs" >/dev/null 2>&1 \
   || compgen -G "$cwd/*.ts" >/dev/null 2>&1; then
  [ -d "$cache_dir" ] || mkdir -p "$cache_dir" 2>/dev/null
  cache_file="$cache_dir/node-${cwd//[\/ ]/_}"
  if [ -n "$(find "$cache_file" -mmin -5 2>/dev/null)" ]; then
    node_ver=$(<"$cache_file")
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

# right-side group: quota usage (yellow), model (orange), effort (red), joined Starship-style with left-pointing arrows
ARROW_L=$'\xee\x82\xb2'   # U+E0B2 powerline left arrow
segs=()   # "color|text" in left-to-right order
# Cache the last quota value per model family with its reset epoch so a fresh render before
# quota loads still shows it without rewriting disk on every unchanged refresh; ignore once reset.
quota_cache="$cache_dir/quota"
if [ -n "$q_pct" ]; then
  need_write=1
  if [ -s "$quota_cache" ]; then
    IFS=' ' read -r c_fam c_label c_pct c_reset < "$quota_cache"
    if [ "$c_fam" = "$q_fam" ] && [ "$c_label" = "$q_label" ] && [ "$c_pct" = "$q_pct" ]; then
      if [ "$c_reset" = "$q_reset" ]; then
        need_write=0
      elif [[ "$c_reset" =~ ^[0-9]+$ && "$q_reset" =~ ^[0-9]+$ ]]; then
        diff=$(( q_reset - c_reset ))
        [ "$diff" -lt 0 ] && diff=$(( -diff ))
        [ "$diff" -le 60 ] && need_write=0
      fi
    fi
  fi
  if [ "$need_write" = 1 ]; then
    [ -d "$cache_dir" ] || mkdir -p "$cache_dir" 2>/dev/null
    printf '%s %s %s %s' "$q_fam" "$q_label" "$q_pct" "$q_reset" > "$quota_cache" 2>/dev/null
  fi
elif [ -s "$quota_cache" ]; then
  IFS=' ' read -r c_fam c_label c_pct c_reset < "$quota_cache"
  if [[ "$c_fam" == "$q_fam" && -n "$c_label" && "$c_pct" =~ ^[0-9]+$ && "$c_reset" =~ ^[0-9]+$ && "$c_reset" -gt "$(date +%s)" ]]; then
    q_label=$c_label
    q_pct=$c_pct
  fi
fi
if [ -n "$q_pct" ]; then
  pct=$q_pct
  filled=$(( (pct + 5) / 10 ))   # 10-cell bar, rounded
  bar=""
  for ((k = 0; k < 10; k++)); do
    if [ "$k" -lt "$filled" ]; then bar+=$'\xe2\x96\x88'; else bar+=$'\xe2\x96\x92'; fi   # █ / ▒
  done
  segs+=("yellow|${q_label:-qt} ${bar} ${pct}%")
else
  # no quota data yet: empty bar placeholder
  segs+=("yellow|qt ▒▒▒▒▒▒▒▒▒▒ --%")
fi
[ -n "$model" ] && segs+=("pill_orange|$model")
[ -n "$effort" ] && segs+=("red|$effort")
right=""
for i in "${!segs[@]}"; do
  c="${segs[$i]%%|*}"; t="${segs[$i]#*|}"
  f="FG_$c"; b="BG_$c"
  if [ "$i" -eq 0 ]; then
    right+="${RESET}${!f}${CAP_L}"
  else
    right+="${!f}${ARROW_L}"
  fi
  right+="${!b}${FG_fg0} ${t} "
  last_f="$f"
done
[ -n "$right" ] && right+="${RESET}${!last_f}${CAP_R}${RESET}"

# ---- right-align the pills ----
# Count characters (not bytes) under a UTF-8 locale; every glyph counts as width 1.
case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
  *[Uu][Tt][Ff]-8*|*[Uu][Tt][Ff]8*) ;;
  *) case "$OSTYPE" in darwin*) export LC_ALL=en_US.UTF-8 ;; *) export LC_ALL=C.UTF-8 ;; esac ;;
esac

# terminal width: statusline JSON (read above), then $COLUMNS, then stty, then tput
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

# Visible text without ANSI codes, in pure bash (no forks). Do not use `${s//ESC[*([0-9;])m/}`:
# that extglob pattern takes seconds on these strings under macOS's Bash 3.2.
strip_ansi() { # $1 -> $REPLY
  local s=$1
  REPLY=
  while [[ $s == *"$ESC"* ]]; do
    REPLY+=${s%%"$ESC"*}
    s=${s#*"$ESC"}
    s=${s#*m}
  done
  REPLY+=$s
}
strip_ansi "$out"; left_plain=$REPLY
strip_ansi "$right"; right_plain=$REPLY

if [ -n "$right" ] && [ -n "$cols" ] && [ "$cols" -gt 0 ]; then
  pad=$(( cols - ${#left_plain} - ${#right_plain} - ${STATUSLINE_MARGIN:-4} ))   # right margin: keeps TUI panel from wrapping
  if [ "$pad" -ge 1 ]; then
    printf '%s%*s%s' "$out" "$pad" "" "$right"
    exit 0
  fi
fi

# fallback: left part, one space, then the pills
[ -n "$right" ] && out+="${right}"
printf '%s' "$out"
