#!/usr/bin/env bash
# Link this repo's skills, subagents, global AGENTS.md and harness files into the harness
# directories listed in harnesses.conf (override with HARNESSES_CONF=<path>).
#
#   ./install.sh          create or repair links (idempotent)
#   ./install.sh --check  report missing links, files a harness still needs, stale harness
#                         files, and anything in a harness directory that does not come from
#                         this repo
#
# Only paths named after something in this repo are touched. Anything already there that is
# not a link into this repo is moved to ~/.agents/backup-<timestamp>/, never deleted.
#
# Written for the macOS system bash (3.2): no associative arrays, no mapfile.

set -euo pipefail

# Entries that tools install and own themselves; --check does not report them.
IGNORE=(android-cli synced .system .trash)

REPO="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONF="${HARNESSES_CONF:-$REPO/harnesses.conf}"
SKILL_SOURCES=("$REPO/skills" "$REPO/.agents/skills")
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$HOME/.agents/backup-$STAMP"

# Parallel arrays filled by load_harnesses, one element per harness.
H_IDS=() H_SKILLS=() H_AGENTS=() H_EXT=() H_ALSO=() H_RULES=()
GLOBAL_RULES="$REPO/global/AGENTS.md"

say() { printf '%s\n' "$*"; }
die() { say "error: $*" >&2; exit 1; }

in_list() {
  local needle=$1 item
  shift
  for item in "$@"; do [[ $item == "$needle" ]] && return 0; done
  return 1
}

is_ignored() { in_list "$1" "${IGNORE[@]}"; }

expand_home() {
  case $1 in
    "~") printf '%s\n' "$HOME" ;;
    "~/"*) printf '%s\n' "$HOME/${1#"~/"}" ;;
    /*) printf '%s\n' "$1" ;;
    *) return 1 ;;
  esac
}

load_harnesses() {
  [[ -f $CONF ]] || die "harness config not found: $CONF"
  local line n=0 id skills agents ext also rules extra dir item
  while IFS= read -r line || [[ -n $line ]]; do
    n=$((n + 1))
    line=${line%%#*}
    [[ $line =~ ^[[:space:]]*$ ]] && continue
    id='' skills='' agents='' ext='' also='' rules='' extra=''
    read -r id skills agents ext also rules extra <<<"$line"
    [[ -n $rules && -z $extra ]] || die "$CONF:$n: expected 6 columns (id skills_dir agents_dir agent_ext also_reads rules_file), got: $line"
    [[ $id =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "$CONF:$n: bad id '$id' (lowercase letters, digits, hyphens)"
    [[ $ext =~ ^[a-z]+$ ]] || die "$CONF:$n: bad agent_ext '$ext'"
    ((${#H_IDS[@]})) && in_list "$id" "${H_IDS[@]}" && die "$CONF:$n: duplicate harness id '$id'"
    skills=$(expand_home "$skills") || die "$CONF:$n: skills_dir must start with ~ or /"
    agents=$(expand_home "$agents") || die "$CONF:$n: agents_dir must start with ~ or /"
    if [[ $also == - ]]; then
      also=''
    else
      dir=''
      for item in ${also//,/ }; do
        item=$(expand_home "$item") || die "$CONF:$n: also_reads entries must start with ~ or /"
        dir+="$item"$'\n'
      done
      also=$dir
    fi
    if [[ $rules == - ]]; then
      rules=''
    else
      rules=$(expand_home "$rules") || die "$CONF:$n: rules_file must start with ~ or /"
    fi
    H_IDS+=("$id") H_SKILLS+=("$skills") H_AGENTS+=("$agents") H_EXT+=("$ext") H_ALSO+=("$also") H_RULES+=("$rules")
  done <"$CONF"
  ((${#H_IDS[@]})) || die "$CONF lists no harnesses"
}

# Print each distinct value given, once, in first-seen order.
uniq_lines() {
  local seen=$'\n' v
  for v in "$@"; do
    [[ -z $v || $seen == *$'\n'"$v"$'\n'* ]] && continue
    seen+="$v"$'\n'
    printf '%s\n' "$v"
  done
}

skill_targets() { uniq_lines "${H_SKILLS[@]}"; }

rules_targets() { uniq_lines ${H_RULES[@]+"${H_RULES[@]}"}; }

# Every directory --check scans for entries that don't come from this repo.
scan_targets() {
  local i line also=()
  for i in "${!H_IDS[@]}"; do
    while IFS= read -r line; do [[ -n $line ]] && also+=("$line"); done <<<"${H_ALSO[$i]}"
  done
  uniq_lines "${H_SKILLS[@]}" ${also[@]+"${also[@]}"} "${H_AGENTS[@]}"
}

# Print every skill directory in the repo as "name<TAB>path"; fail on duplicate names.
repo_skills() {
  local src dir name seen=$'\n'
  for src in "${SKILL_SOURCES[@]}"; do
    [[ -d $src ]] || continue
    for dir in "$src"/*/; do
      [[ -f ${dir}SKILL.md ]] || continue
      dir=${dir%/}
      name=${dir##*/}
      if [[ $seen == *$'\n'"$name"$'\n'* ]]; then
        die "skill '$name' exists in both skills/ and .agents/skills/"
      fi
      seen+="$name"$'\n'
      printf '%s\t%s\n' "$name" "$dir"
    done
  done
}

# Print every subagent as "skill<TAB>agent<TAB>dir"; fail if two skills define the same agent.
repo_subagents() {
  local src dir skill agent seen=$'\n'
  for src in "${SKILL_SOURCES[@]}"; do
    [[ -d $src ]] || continue
    for dir in "$src"/*/subagents/*/; do
      [[ -d $dir ]] || continue
      dir=${dir%/}
      agent=${dir##*/}
      skill=${dir%/subagents/*}
      skill=${skill##*/}
      if [[ $seen == *$'\n'"$agent"$'\n'* ]]; then
        die "subagent '$agent' is defined by more than one skill"
      fi
      seen+="$agent"$'\n'
      printf '%s\t%s\t%s\n' "$skill" "$agent" "$dir"
    done
  done
}

# Move an existing path aside, keeping its location relative to $HOME inside the backup.
backup() {
  local path=$1 rel dest
  rel=${path#"$HOME"/}
  dest="$BACKUP/$rel"
  mkdir -p "$(dirname "$dest")"
  mv "$path" "$dest"
  say "  backed up $path -> $dest"
}

# Make $dest a symlink to $src.
ensure_link() {
  local src=$1 dest=$2
  if [[ -L $dest && $(readlink "$dest") == "$src" ]]; then
    return 0
  fi
  if [[ -e $dest || -L $dest ]]; then
    backup "$dest"
  fi
  mkdir -p "$(dirname "$dest")"
  ln -s "$src" "$dest"
  say "  linked $dest -> $src"
}

# Remove links into this repo whose source no longer exists (a skill deleted from the repo).
prune_dangling() {
  local dir=$1 entry
  for entry in "$dir"/* "$dir"/.[!.]*; do
    [[ -L $entry && ! -e $entry && $(readlink "$entry") == "$REPO"/* ]] || continue
    rm "$entry"
    say "  removed dangling link $entry"
  done
}

install() {
  local skills subagents target name src i skill agent dir file
  load_harnesses
  skills="$(repo_skills)"           # exit on a name collision before anything is changed
  subagents="$(repo_subagents)"
  say "repo: $REPO"
  say "config: $CONF (${H_IDS[*]})"

  while IFS= read -r target; do
    say "$target"
    mkdir -p "$target"
    while IFS=$'\t' read -r name src; do
      [[ -n $name ]] && ensure_link "$src" "$target/$name"
    done <<<"$skills"
    prune_dangling "$target"
  done < <(skill_targets)

  for i in "${!H_IDS[@]}"; do
    say "${H_AGENTS[$i]} (${H_IDS[$i]})"
    while IFS=$'\t' read -r skill agent dir; do
      [[ -n $agent ]] || continue
      file="$dir/${H_IDS[$i]}.${H_EXT[$i]}"
      if [[ -f $file ]]; then
        ensure_link "$file" "${H_AGENTS[$i]}/$agent.${H_EXT[$i]}"
      else
        say "  skipped $agent: no ${file#"$REPO"/} (see ./install.sh --check)"
      fi
    done <<<"$subagents"
    [[ -d ${H_AGENTS[$i]} ]] && prune_dangling "${H_AGENTS[$i]}"
  done

  say "global rules"
  while IFS= read -r target; do
    [[ -n $target ]] && ensure_link "$GLOBAL_RULES" "$target"
  done < <(rules_targets)

  if in_list claude-code "${H_IDS[@]}"; then
    say "$HOME/.claude"
    ensure_link "$REPO/claude/statusline.sh" "$HOME/.claude/statusline.sh"
  fi

  if in_list antigravity "${H_IDS[@]}"; then
    say "$HOME/.gemini/antigravity-cli"
    ensure_link "$REPO/antigravity/statusline.sh" "$HOME/.gemini/antigravity-cli/statusline.sh"
  fi

  [[ -d $BACKUP ]] && say "backups in $BACKUP"
  say "done"
}

# Print the frontmatter 'name:' value of a SKILL.md.
skill_name() {
  awk 'NR == 1 && $0 != "---" { exit }
       NR > 1 && $0 == "---" { exit }
       NR > 1 && /^name:/ { sub(/^name:[[:space:]]*/, ""); gsub(/^["'\'']|["'\'']$/, ""); print; exit }' "$1"
}

# Check one skill folder's layout against the configured harnesses. Prints one line per problem.
check_skill_layout() {
  local name=$1 dir=$2 i f agentdir want declared
  declared=$(skill_name "$dir/SKILL.md")
  [[ $declared == "$name" ]] || say "bad name: ${dir#"$REPO"/}/SKILL.md has name '$declared', folder is '$name'"

  # Per-harness blocks: runs of "- **<id>:**" lines. A block naming any configured harness must
  # name each configured harness exactly once, and nothing else.
  local line_no ids id
  while IFS=$'\t' read -r line_no ids; do
    [[ -n $line_no ]] || continue
    local hit=0 seen=()
    for id in $ids; do in_list "$id" "${H_IDS[@]}" && hit=1; done
    ((hit)) || continue
    for id in "${H_IDS[@]}"; do
      [[ " $ids " == *" $id "* ]] || say "missing: ${dir#"$REPO"/}/SKILL.md:$line_no has no '- **$id:**' line"
    done
    for id in $ids; do
      if ! in_list "$id" "${H_IDS[@]}"; then
        say "stale: ${dir#"$REPO"/}/SKILL.md:$line_no has a line for '$id', not in $(basename "$CONF")"
      elif ((${#seen[@]})) && in_list "$id" "${seen[@]}"; then
        say "duplicate: ${dir#"$REPO"/}/SKILL.md:$line_no has two '- **$id:**' lines"
      fi
      seen+=("$id")
    done
  done < <(awk '
    match($0, /^- \*\*[a-z0-9-]+:\*\*/) {
      id = substr($0, 5, RLENGTH - 7)
      if (!inblock) { start = NR; ids = "" }
      ids = ids " " id; inblock = 1; next
    }
    { if (inblock) print start "\t" ids; inblock = 0 }
    END { if (inblock) print start "\t" ids }' "$dir/SKILL.md")

  for agentdir in "$dir"/subagents/*/; do
    [[ -d $agentdir ]] || continue
    agentdir=${agentdir%/}
    want=()
    for i in "${!H_IDS[@]}"; do
      want+=("${H_IDS[$i]}.${H_EXT[$i]}")
      [[ -f $agentdir/${H_IDS[$i]}.${H_EXT[$i]} ]] || say "missing: ${agentdir#"$REPO"/}/${H_IDS[$i]}.${H_EXT[$i]}"
    done
    for f in "$agentdir"/*; do
      [[ -e $f ]] || continue
      in_list "${f##*/}" "${want[@]}" && continue
      say "stale: ${f#"$REPO"/} (no harness in $(basename "$CONF") uses this file name)"
    done
  done
  return 0
}

check() {
  local skills subagents target entry name src i skill agent dir file dest out problems=0
  load_harnesses
  skills="$(repo_skills)"
  subagents="$(repo_subagents)"

  # Skill links that should exist but are missing or point elsewhere.
  while IFS= read -r target; do
    while IFS=$'\t' read -r name src; do
      [[ -n $name ]] || continue
      if [[ ! -L $target/$name || $(readlink "$target/$name") != "$src" ]]; then
        say "not linked: $target/$name (run ./install.sh)"
        problems=$((problems + 1))
      fi
    done <<<"$skills"
  done < <(skill_targets)

  # Subagent links that should exist but are missing or point elsewhere.
  for i in "${!H_IDS[@]}"; do
    while IFS=$'\t' read -r skill agent dir; do
      [[ -n $agent ]] || continue
      file="$dir/${H_IDS[$i]}.${H_EXT[$i]}"
      [[ -f $file ]] || continue      # reported by the layout check below
      dest="${H_AGENTS[$i]}/$agent.${H_EXT[$i]}"
      if [[ ! -L $dest || $(readlink "$dest") != "$file" ]]; then
        say "not linked: $dest (run ./install.sh)"
        problems=$((problems + 1))
      fi
    done <<<"$subagents"
  done

  # Global rules links that should exist but are missing or point elsewhere.
  while IFS= read -r target; do
    [[ -n $target ]] || continue
    if [[ ! -L $target || $(readlink "$target") != "$GLOBAL_RULES" ]]; then
      say "not linked: $target (run ./install.sh)"
      problems=$((problems + 1))
    fi
  done < <(rules_targets)

  # Status line links that should exist but are missing or point elsewhere.
  if in_list claude-code "${H_IDS[@]}"; then
    dest="$HOME/.claude/statusline.sh"
    if [[ ! -L $dest || $(readlink "$dest") != "$REPO/claude/statusline.sh" ]]; then
      say "not linked: $dest (run ./install.sh)"
      problems=$((problems + 1))
    fi
  fi
  if in_list antigravity "${H_IDS[@]}"; then
    dest="$HOME/.gemini/antigravity-cli/statusline.sh"
    if [[ ! -L $dest || $(readlink "$dest") != "$REPO/antigravity/statusline.sh" ]]; then
      say "not linked: $dest (run ./install.sh)"
      problems=$((problems + 1))
    fi
  fi

  # Skill layout: frontmatter name, per-harness lines and subagent files per configured harness.
  while IFS=$'\t' read -r name src; do
    [[ -n $name ]] || continue
    out=$(check_skill_layout "$name" "$src")
    [[ -n $out ]] || continue
    say "$out"
    problems=$((problems + $(printf '%s\n' "$out" | wc -l)))
  done <<<"$skills"

  # Anything in a harness directory that does not link into this repo.
  while IFS= read -r target; do
    [[ -d $target ]] || continue
    for entry in "$target"/* "$target"/.[!.]*; do
      [[ -e $entry || -L $entry ]] || continue
      name=${entry##*/}
      is_ignored "$name" && continue
      [[ -L $entry && $(readlink "$entry") == "$REPO"/* && -e $entry ]] && continue
      if [[ -L $entry ]]; then
        say "not from repo: $entry -> $(readlink "$entry")"
      else
        say "not from repo: $entry"
      fi
      problems=$((problems + 1))
    done
  done < <(scan_targets)

  if ((problems)); then
    say "$problems problem(s)"
    return 1
  fi
  say "ok: ${H_IDS[*]}: every skill, subagent and global rules file is linked, complete, and comes from this repo"
}

case "${1:-}" in
  "") install ;;
  --check) check ;;
  *) say "usage: $0 [--check]" >&2; exit 2 ;;
esac
