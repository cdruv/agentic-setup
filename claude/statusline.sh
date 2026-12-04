#!/bin/bash
# Claude Code status line: model effort | git | context | autocompact | 5h usage | 7d usage | cwd

input=$(cat)

{
  read -r model
  read -r model_id
  read -r effort
  read -r dir
  read -r project_dir
  read -r ctx_used
  read -r ctx_size
  read -r five
  read -r five_reset
  read -r week
  read -r week_reset
} < <(echo "$input" | jq -r '
  (.model.display_name // "?"),
  ((.model.id // "") | sub("\\[.*$"; "")),
  (.effort.level // .effort // ""),
  (.workspace.current_dir // .cwd // ""),
  (.workspace.project_dir // .workspace.current_dir // .cwd // ""),
  (.context_window.total_input_tokens // ""),
  (.context_window.context_window_size // ""),
  (.rate_limits.five_hour.used_percentage // ""),
  (.rate_limits.five_hour.resets_at // ""),
  (.rate_limits.seven_day.used_percentage // ""),
  (.rate_limits.seven_day.resets_at // "")')

reset=$'\033[0m'
dim=$'\033[2m'
cyan=$'\033[36m'
magenta=$'\033[35m'
green=$'\033[32m'
yellow=$'\033[33m'
red=$'\033[31m'

sep="${dim} | ${reset}"

# Green below 50%, yellow below 80%, red from there up.
pct() {
  local n color
  n=$(printf '%.0f' "$1")
  if [ "$n" -ge 80 ]; then color=$red
  elif [ "$n" -ge 50 ]; then color=$yellow
  else color=$green
  fi
  printf '%s%s%%%s' "$color" "$n" "$reset"
}

out="${cyan}${model}${reset}"
[ -n "$effort" ] && out="${out} ${dim}${effort}${reset}"

# Git: branch (or short SHA when detached), * if dirty, ahead/behind upstream.
if [ -n "$dir" ] && git -C "$dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  g() { git -C "$dir" --no-optional-locks "$@" 2>/dev/null; }
  branch=$(g symbolic-ref --short HEAD || g rev-parse --short HEAD)
  if [ -n "$branch" ]; then
    git_seg="${magenta}${branch}${reset}"
    [ -n "$(g status --porcelain | head -n 1)" ] && git_seg="${git_seg}${yellow}*${reset}"
    counts=$(g rev-list --left-right --count '@{upstream}...HEAD')
    if [ -n "$counts" ]; then
      read -r behind ahead <<<"$counts"
      [ "$ahead" -gt 0 ] && git_seg="${git_seg} ${green}↑${ahead}${reset}"
      [ "$behind" -gt 0 ] && git_seg="${git_seg} ${red}↓${behind}${reset}"
    fi
    out="${out}${sep}${git_seg}"
  fi
fi

# 84000 -> 84k, 1000000 -> 1M
tok() {
  awk -v n="$1" 'BEGIN { if (n >= 1000000) printf "%.1fM", n/1000000; else printf "%.0fk", n/1000 }' | sed 's/\.0M/M/'
}

if [ -n "$ctx_used" ] && [ -n "$ctx_size" ] && [ "$ctx_size" -gt 0 ]; then
  ctx_pct=$(awk -v u="$ctx_used" -v s="$ctx_size" 'BEGIN { print u * 100 / s }')
  out="${out}${sep}ctx: $(pct "$ctx_pct") ${dim}($(tok "$ctx_used")/$(tok "$ctx_size"))${reset}"
else
  out="${out}${sep}ctx: ${dim}--${reset}"
fi

# Autocompact isn't in the status line JSON, so resolve it from env and settings:
# prints "off", "auto", a token count, or an env value like "200k".
autocompact() {
  if [ -n "$DISABLE_COMPACT" ] || [ -n "$DISABLE_AUTO_COMPACT" ]; then
    echo off
    return
  fi
  local f files=()
  # Later files win: user < project < local.
  for f in "$HOME/.claude/settings.json" "$project_dir/.claude/settings.json" "$project_dir/.claude/settings.local.json"; do
    [ -f "$f" ] && files+=("$f")
  done
  local merged
  merged=$(jq -rs --arg m "$model_id" 'reduce .[] as $f ({}; . * $f)
    | if .autoCompactEnabled == false then "off"
      else (.modelSettings[$m].autoCompactWindow // .autoCompactWindow // "auto") end' "${files[@]}" /dev/null 2>/dev/null)
  if [ "$merged" != "off" ] && [ -n "$CLAUDE_CODE_AUTO_COMPACT_WINDOW" ]; then
    echo "$CLAUDE_CODE_AUTO_COMPACT_WINDOW"
  else
    echo "${merged:-auto}"
  fi
}

ac=$(autocompact)
case "$ac" in
  off) out="${out}${sep}ac: ${yellow}off${reset}" ;;
  *[!0-9]*|'') out="${out}${sep}ac: ${dim}${ac}${reset}" ;;
  *) out="${out}${sep}ac: ${dim}$(tok "$ac")${reset}" ;;
esac

if [ -n "$five" ]; then
  out="${out}${sep}5h: $(pct "$five")"
  [ -n "$five_reset" ] && out="${out} ${dim}(resets $(date -r "$five_reset" '+%H:%M'))${reset}"
fi

if [ -n "$week" ]; then
  out="${out}${sep}7d: $(pct "$week")"
  [ -n "$week_reset" ] && out="${out} ${dim}(resets $(date -r "$week_reset" '+%a %H:%M'))${reset}"
fi

if [ -n "$dir" ]; then
  out="${out}${sep}${dim}${dir/#$HOME/~}${reset}"
fi

printf '%s' "$out"
