#!/usr/bin/env bash
# Link this repo's skills, subagents and Claude files into the harness directories.
#
#   ./install.sh          create or repair links (idempotent)
#   ./install.sh --check  report anything in a harness directory that does not come from this repo
#
# Only paths named after something in this repo are touched. Anything already there that is
# not a link into this repo is moved to ~/.agents/backup-<timestamp>/, never deleted.

set -euo pipefail

# Entries that tools install and own themselves; --check does not report them.
IGNORE=(android-cli synced .system)

# Skill directories that get a link per skill. Optional ones are used only if they exist.
REQUIRED_TARGETS=("$HOME/.agents/skills" "$HOME/.claude/skills")
OPTIONAL_TARGETS=("$HOME/.gemini/antigravity/skills" "$HOME/.junie/skills")
# Harness skill directories that are not linked into (they read ~/.agents/skills) but are
# still scanned by --check so installs made outside the repo show up.
SCAN_ONLY=("$HOME/.codex/skills" "$HOME/.cursor/skills" "$HOME/.gemini/skills" "$HOME/.copilot/skills")

REPO="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_SOURCES=("$REPO/skills" "$REPO/.agents/skills")
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$HOME/.agents/backup-$STAMP"

say() { printf '%s\n' "$*"; }

is_ignored() {
  local name=$1 i
  for i in "${IGNORE[@]}"; do [[ $name == "$i" ]] && return 0; done
  return 1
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
        say "error: skill '$name' exists in both skills/ and .agents/skills/" >&2
        exit 1
      fi
      seen+="$name"$'\n'
      printf '%s\t%s\n' "$name" "$dir"
    done
  done
}

link_targets() {
  local t
  for t in "${REQUIRED_TARGETS[@]}"; do printf '%s\n' "$t"; done
  for t in "${OPTIONAL_TARGETS[@]}"; do [[ -d $t ]] && printf '%s\n' "$t"; done
  return 0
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
  local skills target name src f
  skills="$(repo_skills)"   # exits on a name collision before anything is changed
  say "repo: $REPO"

  while IFS= read -r target; do
    say "$target"
    mkdir -p "$target"
    while IFS=$'\t' read -r name src; do
      [[ -n $name ]] && ensure_link "$src" "$target/$name"
    done <<<"$skills"
    prune_dangling "$target"
  done < <(link_targets)

  say "$HOME/.claude"
  ensure_link "$REPO/claude/statusline.sh" "$HOME/.claude/statusline.sh"
  for f in "$REPO"/claude/agents/*.md; do
    [[ -f $f ]] && ensure_link "$f" "$HOME/.claude/agents/${f##*/}"
  done
  [[ -d $HOME/.claude/agents ]] && prune_dangling "$HOME/.claude/agents"

  [[ -d $BACKUP ]] && say "backups in $BACKUP"
  say "done"
}

check() {
  local skills target entry name src problems=0
  skills="$(repo_skills)"

  # Links that should exist but are missing or point elsewhere.
  while IFS= read -r target; do
    while IFS=$'\t' read -r name src; do
      [[ -n $name ]] || continue
      if [[ ! -L $target/$name || $(readlink "$target/$name") != "$src" ]]; then
        say "not linked: $target/$name (run ./install.sh)"
        problems=$((problems + 1))
      fi
    done <<<"$skills"
  done < <(link_targets)

  # Anything in a harness directory that does not link into this repo.
  for target in $(link_targets) "${SCAN_ONLY[@]}"; do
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
  done

  if ((problems)); then
    say "$problems problem(s)"
    return 1
  fi
  say "ok: every skill in the harness directories comes from this repo or is tool-owned"
}

case "${1:-}" in
  "") install ;;
  --check) check ;;
  *) say "usage: $0 [--check]" >&2; exit 2 ;;
esac
