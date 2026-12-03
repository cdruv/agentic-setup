#!/bin/bash
# Antigravity CLI status line (stacked below default): git | context | 5h usage | 7d usage | cwd

input=$(cat)

{
  read -r dir
  read -r ctx
  read -r ctx_size
  read -r five
  read -r five_reset
  read -r week
  read -r week_reset
  read -r width
} < <(echo "$input" | jq -r '
  def active_q:
    if . != null and (.disabled // false) == false and .remaining_fraction != null then . else null end;
  def used_pct:
    active_q | if . then (((1 - .remaining_fraction) * 100) | if . < 0 then 0 elif . > 100 then 100 else . end) else "" end;
  def reset_epoch:
    active_q | if . then
      (if (.reset_time // "") != "" then (try (.reset_time | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) catch null) else null end)
      // (if .reset_in_seconds != null and .reset_in_seconds > 0 then ((now + .reset_in_seconds) | floor) else null end)
      // ""
    else "" end;

  (.model.display_name // "") as $dn
  | (.model.id // "") as $mid
  | (if ($mid + " " + $dn) | test("claude|gpt"; "i") then "3p" else "gemini" end) as $pool
  | (.quota[$pool + "-5h"] // null) as $q5
  | (.quota[$pool + "-weekly"] // null) as $qw
  | (.workspace.current_dir // .cwd // ""),
    (.context_window.used_percentage // ""),
    (.context_window.context_window_size // ""),
    ($q5 | used_pct),
    ($q5 | reset_epoch),
    ($qw | used_pct),
    ($qw | reset_epoch),
    (.terminal_width // "")')

reset=$'\033[0m'
dim=$'\033[2m'
magenta=$'\033[35m'
green=$'\033[32m'
yellow=$'\033[33m'
red=$'\033[31m'

sep="${dim} | ${reset}"
out=""

add() {
  if [ -n "$out" ]; then out="${out}${sep}$1"; else out="$1"; fi
}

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
    add "$git_seg"
  fi
fi

# 84000 -> 84k, 1000000 -> 1M
tok() {
  awk -v n="$1" 'BEGIN { if (n >= 1000000) printf "%.1fM", n/1000000; else printf "%.0fk", n/1000 }' | sed 's/\.0M/M/'
}

if [ -n "$ctx" ]; then
  ctx_seg="ctx: $(pct "$ctx")"
  if [ -n "$ctx_size" ]; then
    used=$(awk -v p="$ctx" -v s="$ctx_size" 'BEGIN { printf "%d", p * s / 100 }')
    ctx_seg="${ctx_seg} ${dim}($(tok "$used")/$(tok "$ctx_size"))${reset}"
  fi
  add "$ctx_seg"
else
  add "ctx: ${dim}--${reset}"
fi

if [ -n "$five" ]; then
  five_seg="5h: $(pct "$five")"
  [ -n "$five_reset" ] && five_seg="${five_seg} ${dim}(resets $(date -r "$five_reset" '+%H:%M'))${reset}"
  add "$five_seg"
fi

if [ -n "$week" ]; then
  week_seg="7d: $(pct "$week")"
  [ -n "$week_reset" ] && week_seg="${week_seg} ${dim}(resets $(date -r "$week_reset" '+%a %H:%M'))${reset}"
  add "$week_seg"
fi

if [ -n "$dir" ]; then
  add "${dim}${dir/#$HOME/~}${reset}"
fi

if [ -n "$width" ] && [ "$width" -gt 0 ] 2>/dev/null; then
  plain=$(printf '%s' "$out" | sed $'s/\033\\[[0-9;]*m//g')
  pad=$((width - ${#plain} - 1))
  [ "$pad" -gt 0 ] && printf '%*s' "$pad" ''
fi

printf '%s' "$out"
