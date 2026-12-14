#!/usr/bin/env bash
# Install this repo's skills, subagents, global AGENTS.md and harness files into the harness
# directories listed in harnesses.conf (override with HARNESSES_CONF=<path>).
#
#   ./install.sh               copy what HEAD records into a read-only release,
#                              ~/.agents/agentic-setup/releases/<VERSION>/, and link every
#                              harness into it (idempotent; also enables the pre-commit hook)
#   ./install.sh --check       report missing links, files a harness still needs, stale harness
#                              files, anything in a harness directory that does not come from the
#                              installed release, edits to the release, and VERSION bumps still due
#   ./install.sh --pre-commit  run by .githooks/pre-commit: refuse a commit whose VERSION bump is
#                              too small for what changed
#
# Versions are major.minor.patch. versioning.conf says which bump a changed path needs. Installing
# needs a clean working tree, and replaces the installed release only when VERSION went up far
# enough for what changed since; reinstalling the same content repairs links.
#
# Only paths named after something in this repo are touched. Anything already there that is
# not a link made by this script is moved to ~/.agents/backup-<timestamp>/, never deleted.
#
# Written for the macOS system bash (3.2): no associative arrays, no mapfile.

set -euo pipefail

# Entries that tools install and own themselves; --check does not report them.
IGNORE=(android-cli synced .system .trash)

REPO="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONF="${HARNESSES_CONF:-$REPO/harnesses.conf}"
VERSIONING="$REPO/versioning.conf"
HOOKS_DIR=.githooks
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$HOME/.agents/backup-$STAMP"
STATE="$HOME/.agents/agentic-setup"
RELEASES="$STATE/releases"
INSTALLED="$STATE/installed"
INSTALLED_MANIFEST="$STATE/installed.manifest"
SEMVER='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'

# The tree links point into, set by set_source_root: the installed release, or the checkout when
# --check validates the working tree's layout.
SRC='' SKILL_SOURCES=() GLOBAL_RULES=''

CODEX_AGENTS='' CODEX_EXT=''
# Parallel arrays filled by load_harnesses, one element per harness.
H_IDS=() H_SKILLS=() H_AGENTS=() H_EXT=() H_ALSO=() H_RULES=()
# Parallel arrays filled by load_versioning, one element per versioning.conf line.
V_LEVEL=() V_PATH=()
# Filled by read_installed.
I_VERSION='' I_COMMIT=''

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

git_repo() { git -C "$REPO" "$@"; }

require_checkout() {
  [[ $(git_repo rev-parse --show-toplevel 2>/dev/null) == "$REPO" ]] ||
    die "$REPO is not the agentic-setup git checkout; run install.sh from there"
}

set_source_root() {
  SRC=$1
  SKILL_SOURCES=("$SRC/skills" "$SRC/.agents/skills")
  GLOBAL_RULES="$SRC/global/AGENTS.md"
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
    [[ $id == codex ]] && CODEX_AGENTS=$agents CODEX_EXT=$ext
    H_IDS+=("$id") H_SKILLS+=("$skills") H_AGENTS+=("$agents") H_EXT+=("$ext") H_ALSO+=("$also") H_RULES+=("$rules")
  done <"$CONF"
  ((${#H_IDS[@]})) || die "$CONF lists no harnesses"
}

load_versioning() {
  [[ -f $VERSIONING ]] || die "versioning config not found: $VERSIONING"
  local line n=0 level path extra
  while IFS= read -r line || [[ -n $line ]]; do
    n=$((n + 1))
    line=${line%%#*}
    [[ $line =~ ^[[:space:]]*$ ]] && continue
    level='' path='' extra=''
    read -r level path extra <<<"$line"
    [[ -n $path && -z $extra ]] || die "$VERSIONING:$n: expected 2 columns (level path), got: $line"
    case $level in
      none | patch | minor) ;;
      *) die "$VERSIONING:$n: level must be none, patch or minor, got '$level'" ;;
    esac
    V_LEVEL+=("$level") V_PATH+=("$path")
  done <"$VERSIONING"
}

valid_version() { [[ $1 =~ $SEMVER ]]; }

rank() {
  case $1 in
    none) echo 0 ;;
    patch) echo 1 ;;
    minor) echo 2 ;;
    major) echo 3 ;;
  esac
}

# Print the bump a changed path needs: its first matching versioning.conf line, else minor.
path_level() {
  local path=$1 i pattern
  for i in ${V_PATH[@]+"${!V_PATH[@]}"}; do
    pattern=${V_PATH[$i]}
    if [[ $path == "$pattern" || ($pattern == */ && $path == "$pattern"*) ]]; then
      printf '%s\n' "${V_LEVEL[$i]}"
      return
    fi
  done
  printf 'minor\n'
}

# Print "level<TAB>path": the largest bump the paths on stdin need, and the first path needing it.
required_level() {
  local path level best=none why=''
  while IFS= read -r path; do
    [[ -n $path ]] || continue
    level=$(path_level "$path")
    if (($(rank "$level") > $(rank "$best"))); then
      best=$level why=$path
    fi
  done
  printf '%s\t%s\n' "$best" "$why"
}

# Print which part of the version went up from $1 to $2 (major, minor, patch), none, or down.
bump_level() {
  local old new i names=(major minor patch)
  IFS=. read -r -a old <<<"$1"
  IFS=. read -r -a new <<<"$2"
  for i in 0 1 2; do
    if ((new[i] > old[i])); then
      printf '%s\n' "${names[$i]}"
      return
    fi
    ((new[i] < old[i])) && { printf 'down\n'; return; }
  done
  printf 'none\n'
}

next_version() {
  local v
  IFS=. read -r -a v <<<"$1"
  case $2 in
    major) printf '%s.0.0\n' "$((v[0] + 1))" ;;
    minor) printf '%s.%s.0\n' "${v[0]}" "$((v[1] + 1))" ;;
    patch) printf '%s.%s.%s\n' "${v[0]}" "${v[1]}" "$((v[2] + 1))" ;;
  esac
}

# Read changed paths on stdin and fail, saying why, if going from version $1 to $2 does not cover
# them. With $3 = exact, $2 must also be $1 or the version right after it.
verify_bump() {
  local old=$1 new=$2 mode=$3 result need why got
  result=$(required_level)
  need=${result%%$'\t'*} why=${result#*$'\t'}
  got=$(bump_level "$old" "$new")
  if [[ $got == down ]]; then
    say "VERSION $new is lower than $old"
    return 1
  fi
  if [[ $mode == exact && $got != none && $new != "$(next_version "$old" "$got")" ]]; then
    say "VERSION $old -> $new skips versions: the next $got version is $(next_version "$old" "$got")"
    return 1
  fi
  if (($(rank "$got") < $(rank "$need"))); then
    say "$why changed, which needs at least a $need bump from $old: set VERSION to $(next_version "$old" "$need") or higher"
    return 1
  fi
}

# Print the paths a commit of the index ($1 = cached) or of the working tree ($1 = worktree)
# would change relative to revision $2.
changed_since() {
  if [[ $1 == cached ]]; then
    git_repo diff --cached --name-only --no-renames "$2"
  else
    git_repo diff --name-only --no-renames "$2"
    git_repo ls-files --others --exclude-standard
  fi
}

# Print why committing the index ($1 = cached) or the working tree ($1 = worktree) as version $2
# would break the versioning rules: the bump must cover everything changed since the previous
# version, and an installed version's content is final.
pending_problems() {
  local mode=$1 new=$2 head base_rev='' base='' introduced
  if ! valid_version "$new"; then
    say "VERSION '$new' is not major.minor.patch"
    return
  fi
  if head=$(git_repo show HEAD:VERSION 2>/dev/null); then
    if [[ $new != "$head" ]]; then
      base_rev=HEAD base=$head
    else
      introduced=$(git_repo rev-list --first-parent -1 HEAD -- VERSION)
      base=$(git_repo show "$introduced^:VERSION" 2>/dev/null) && base_rev="$introduced^" || base=''
    fi
  fi
  if [[ -n $base ]]; then
    changed_since "$mode" "$base_rev" | verify_bump "$base" "$new" exact || true
  fi
  if read_installed && [[ $I_VERSION == "$new" ]] && git_repo cat-file -e "$I_COMMIT^{commit}" 2>/dev/null; then
    changed_since "$mode" "$I_COMMIT" | verify_bump "$I_VERSION" "$new" exact |
      sed "s/^/version $new is installed, so its content is final: /" || true
  fi
}

read_installed() {
  [[ -f $INSTALLED && -f $INSTALLED_MANIFEST ]] || return 1
  read -r I_VERSION I_COMMIT <"$INSTALLED" || true
  valid_version "$I_VERSION" && [[ $I_COMMIT =~ ^[0-9a-f]{40,64}$ ]] ||
    die "$INSTALLED is corrupt; delete $STATE and run ./install.sh"
}

manifest_of() {
  git_repo -c core.quotepath=off ls-tree -r --full-tree "$1" | LC_ALL=C sort
}

# Print the paths whose content or mode differ between the installed release and revision $1.
changed_since_installed() {
  LC_ALL=C comm -3 <(LC_ALL=C sort "$INSTALLED_MANIFEST") <(manifest_of "$1") |
    awk -F'\t' '{ print $NF }' | LC_ALL=C sort -u
}

# Print "mode<TAB>sha<TAB>path" for every file under release directory $1, as git would record it.
release_listing() {
  local dir=$1 path i files=() shas=() mode
  while IFS= read -r path; do files+=("$path"); done < <(cd "$dir" && find . -type f | sed 's|^\./||')
  if ((${#files[@]})); then
    while IFS= read -r path; do shas+=("$path"); done < <(cd "$dir" && git hash-object --no-filters -- "${files[@]}")
    for i in "${!files[@]}"; do
      mode=100644
      [[ -x $dir/${files[$i]} ]] && mode=100755
      printf '%s\t%s\t%s\n' "$mode" "${shas[$i]}" "${files[$i]}"
    done
  fi
  (cd "$dir" && find . ! -type f ! -type d | sed 's|^\./|other\t-\t|')
}

# Print one line per file of the installed release in $1 that differs from the installed manifest.
verify_release() {
  local dir=$1
  LC_ALL=C comm -3 \
    <(awk -F'\t' '{ split($1, m, " "); print m[1] "\t" m[3] "\t" $2 }' "$INSTALLED_MANIFEST" | LC_ALL=C sort) \
    <(release_listing "$dir" | LC_ALL=C sort) |
    awk -F'\t' '{ print $NF }' | LC_ALL=C sort -u |
    sed "s|^|changed since install: $dir/|; s|\$| (run ./install.sh to restore it)|"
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

# Print every skill directory under $SRC as "name<TAB>path"; fail on duplicate names.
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

# Print every subagent under $SRC as "skill<TAB>agent<TAB>dir"; fail if two skills define the same agent.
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

# A link target this script made: into a release, or into the checkout (before releases existed).
is_ours() { [[ $1 == "$REPO"/* || $1 == "$RELEASES"/* ]]; }

# Move an existing path aside, keeping its location relative to $HOME inside the backup.
backup() {
  local path=$1 rel dest
  rel=${path#"$HOME"/}
  dest="$BACKUP/$rel"
  mkdir -p "$(dirname "$dest")"
  mv "$path" "$dest"
  say "  backed up $path -> $dest"
}

# Codex discovers symlinked roles but opens their TOML without following symlinks at spawn.
is_codex_agent_path() {
  [[ -n $CODEX_AGENTS && ${1%/*} == "$CODEX_AGENTS" && $1 == *."$CODEX_EXT" ]]
}

verify_codex_hardlinks() {
  local probe dest
  [[ -n $CODEX_AGENTS ]] || return 0
  mkdir -p "$CODEX_AGENTS"
  probe=$(mktemp "$RELEASES/.link-test.XXXXXX")
  dest="$CODEX_AGENTS/${probe##*/}"
  if ! ln "$probe" "$dest"; then
    rm "$probe"
    die "Codex agents require hard links between $RELEASES and $CODEX_AGENTS on the same filesystem"
  fi
  rm "$dest" "$probe"
}

link_matches() {
  local src=$1 dest=$2
  if is_codex_agent_path "$dest"; then
    [[ -f $dest && ! -L $dest && ! -L $src && $dest -ef $src ]]
  else
    [[ -L $dest && $(readlink "$dest") == "$src" ]]
  fi
}

is_codex_agent_link() {
  local root=$1 dest=$2 name=${2##*/} file
  is_codex_agent_path "$dest" || return 1
  for file in "$root"/{skills,.agents/skills}/*/subagents/"${name%.*}"/codex."$CODEX_EXT"; do
    link_matches "$file" "$dest" && return 0
  done
  return 1
}

ensure_link() {
  local src=$1 dest=$2
  link_matches "$src" "$dest" && return 0
  if [[ -L $dest ]]; then
    is_ours "$(readlink "$dest")" && rm "$dest"
  fi
  if [[ -e $dest || -L $dest ]]; then
    backup "$dest"
  fi
  mkdir -p "$(dirname "$dest")"
  if is_codex_agent_path "$dest"; then
    ln "$src" "$dest"
  else
    ln -s "$src" "$dest"
  fi
  say "  linked $dest -> $src"
}

# Remove links this script made that no longer lead into the installed release: a skill deleted
# from the repo, or a link left by an older release.
prune_stale() {
  local dir=$1 entry dest
  for entry in "$dir"/* "$dir"/.[!.]*; do
    [[ -L $entry ]] || continue
    dest=$(readlink "$entry")
    is_ours "$dest" || continue
    [[ $dest == "$SRC"/* && -e $entry ]] && continue
    rm "$entry"
    say "  removed stale link $entry"
  done
}

remove_tree() {
  chmod -R u+w "$1"
  rm -rf "$1"
}

install() {
  local skills subagents target name src i skill agent dir file commit version incoming release entry out
  require_checkout
  load_harnesses
  load_versioning
  [[ -z $(git_repo status --porcelain) ]] ||
    die "uncommitted changes in $REPO: install.sh installs only what HEAD records, so commit them first"
  commit=$(git_repo rev-parse HEAD)
  version=$(git_repo show HEAD:VERSION 2>/dev/null) || die "HEAD has no VERSION file"
  valid_version "$version" || die "VERSION '$version' is not major.minor.patch"
  if read_installed; then
    out=$(changed_since_installed HEAD | verify_bump "$I_VERSION" "$version" range) ||
      die "cannot replace installed version $I_VERSION with $version: $out"
  fi
  say "repo: $REPO"
  say "version: $version (commit ${commit:0:12})"
  say "config: $CONF (${H_IDS[*]})"

  mkdir -p "$RELEASES"
  verify_codex_hardlinks
  release="$RELEASES/$version"
  if [[ $I_VERSION != "$version" || ! -d $release ||
        -n $(changed_since_installed HEAD) || -n $(verify_release "$release") ]]; then
    incoming=$(mktemp -d "$RELEASES/.incoming.XXXXXX")
    git_repo archive --format=tar "$commit" | tar -x -f - -C "$incoming"
    set_source_root "$incoming"
    skills="$(repo_skills)"
    subagents="$(repo_subagents)"

    if [[ -n $I_VERSION && -n $CODEX_AGENTS ]]; then
      for entry in "$CODEX_AGENTS"/*."$CODEX_EXT"; do
        is_codex_agent_link "$RELEASES/$I_VERSION" "$entry" && rm -f "$entry"
      done
    fi
    [[ -e $release ]] && remove_tree "$release"
    mv "$incoming" "$release"
  fi
  chmod -R a-w "$release"
  say "release: $release"
  set_source_root "$release"
  skills="$(repo_skills)"
  subagents="$(repo_subagents)"

  while IFS= read -r target; do
    say "$target"
    mkdir -p "$target"
    while IFS=$'\t' read -r name src; do
      [[ -n $name ]] && ensure_link "$src" "$target/$name"
    done <<<"$skills"
    prune_stale "$target"
  done < <(skill_targets)

  for i in "${!H_IDS[@]}"; do
    say "${H_AGENTS[$i]} (${H_IDS[$i]})"
    while IFS=$'\t' read -r skill agent dir; do
      [[ -n $agent ]] || continue
      file="$dir/${H_IDS[$i]}.${H_EXT[$i]}"
      if [[ -f $file ]]; then
        ensure_link "$file" "${H_AGENTS[$i]}/$agent.${H_EXT[$i]}"
      else
        say "  skipped $agent: no ${file#"$SRC"/} (see ./install.sh --check)"
      fi
    done <<<"$subagents"
    [[ -d ${H_AGENTS[$i]} ]] && prune_stale "${H_AGENTS[$i]}"
  done

  say "global rules"
  while IFS= read -r target; do
    [[ -n $target ]] && ensure_link "$GLOBAL_RULES" "$target"
  done < <(rules_targets)

  if in_list claude-code "${H_IDS[@]}"; then
    say "$HOME/.claude"
    ensure_link "$SRC/claude/statusline.sh" "$HOME/.claude/statusline.sh"
  fi

  if in_list antigravity "${H_IDS[@]}"; then
    say "$HOME/.gemini/antigravity-cli"
    ensure_link "$SRC/antigravity/statusline.sh" "$HOME/.gemini/antigravity-cli/statusline.sh"
  fi

  manifest_of "$commit" >"$INSTALLED_MANIFEST.tmp"
  mv "$INSTALLED_MANIFEST.tmp" "$INSTALLED_MANIFEST"
  printf '%s %s\n' "$version" "$commit" >"$INSTALLED.tmp"
  mv "$INSTALLED.tmp" "$INSTALLED"

  for entry in "$RELEASES"/* "$RELEASES"/.[!.]*; do
    [[ -e $entry && $entry != "$release" ]] || continue
    remove_tree "$entry"
    say "  removed old release $entry"
  done

  if [[ $(git_repo config --get core.hooksPath || true) != "$HOOKS_DIR" ]]; then
    git_repo config core.hooksPath "$HOOKS_DIR"
    say "enabled the pre-commit hook ($HOOKS_DIR)"
  fi

  [[ -d $BACKUP ]] && say "backups in $BACKUP"
  say "done: version $version installed"
}

pre_commit() {
  local new out
  require_checkout
  load_versioning
  new=$(git_repo show :VERSION 2>/dev/null) || die "commit refused: VERSION is missing from the commit"
  out=$(pending_problems cached "$new")
  [[ -z $out ]] && return 0
  say "commit refused (versioning.conf says which bump each path needs):" >&2
  printf '%s\n' "$out" | sed 's/^/  /' >&2
  exit 1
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

# Print one line per link the installed release in $SRC needs that is missing or points elsewhere.
check_links() {
  local skills subagents target name src i skill agent dir file dest
  skills="$(repo_skills)"
  subagents="$(repo_subagents)"

  while IFS= read -r target; do
    while IFS=$'\t' read -r name src; do
      [[ -n $name ]] || continue
      [[ -L $target/$name && $(readlink "$target/$name") == "$src" ]] || say "not linked: $target/$name (run ./install.sh)"
    done <<<"$skills"
  done < <(skill_targets)

  for i in "${!H_IDS[@]}"; do
    while IFS=$'\t' read -r skill agent dir; do
      [[ -n $agent ]] || continue
      file="$dir/${H_IDS[$i]}.${H_EXT[$i]}"
      [[ -f $file ]] || continue      # reported by the layout check
      dest="${H_AGENTS[$i]}/$agent.${H_EXT[$i]}"
      link_matches "$file" "$dest" || say "not linked: $dest (run ./install.sh)"
    done <<<"$subagents"
  done

  while IFS= read -r target; do
    [[ -n $target ]] || continue
    [[ -L $target && $(readlink "$target") == "$GLOBAL_RULES" ]] || say "not linked: $target (run ./install.sh)"
  done < <(rules_targets)

  if in_list claude-code "${H_IDS[@]}"; then
    dest="$HOME/.claude/statusline.sh"
    [[ -L $dest && $(readlink "$dest") == "$SRC/claude/statusline.sh" ]] || say "not linked: $dest (run ./install.sh)"
  fi
  if in_list antigravity "${H_IDS[@]}"; then
    dest="$HOME/.gemini/antigravity-cli/statusline.sh"
    [[ -L $dest && $(readlink "$dest") == "$SRC/antigravity/statusline.sh" ]] || say "not linked: $dest (run ./install.sh)"
  fi
  return 0
}

# Print one line per entry in a harness directory that is not a live link into $SRC.
check_foreign() {
  local target entry
  while IFS= read -r target; do
    [[ -d $target ]] || continue
    for entry in "$target"/* "$target"/.[!.]*; do
      [[ -e $entry || -L $entry ]] || continue
      is_ignored "${entry##*/}" && continue
      is_codex_agent_link "$SRC" "$entry" && continue
      [[ -L $entry && $(readlink "$entry") == "$SRC"/* && -e $entry ]] && continue
      if [[ -L $entry ]]; then
        say "not from the installed release: $entry -> $(readlink "$entry")"
      else
        say "not from the installed release: $entry"
      fi
    done
  done < <(scan_targets)
}

check() {
  local problems=0 name src skills out head release=''
  require_checkout
  load_harnesses
  load_versioning

  report() {
    [[ -n $1 ]] || return 0
    say "$1"
    problems=$((problems + $(printf '%s\n' "$1" | wc -l)))
  }

  [[ $(git_repo config --get core.hooksPath || true) == "$HOOKS_DIR" ]] ||
    report "pre-commit hook not enabled: core.hooksPath is not $HOOKS_DIR (run ./install.sh)"

  if [[ -f $REPO/VERSION ]]; then
    report "$(pending_problems worktree "$(<"$REPO/VERSION")")"
  else
    report "VERSION is missing"
  fi

  if read_installed; then
    release="$RELEASES/$I_VERSION"
    if [[ -d $release ]]; then
      report "$(verify_release "$release")"
    else
      report "installed release is missing: $release (run ./install.sh)"
      release=''
    fi
    if [[ -n $(changed_since_installed HEAD) ]]; then
      head=$(git_repo show HEAD:VERSION 2>/dev/null || echo none)
      report "not installed: HEAD is version $head, installed is $I_VERSION (run ./install.sh)"
      if valid_version "$head"; then
        out=$(changed_since_installed HEAD | verify_bump "$I_VERSION" "$head" range) ||
          report "install would be refused: $out"
      fi
    fi
  else
    report "nothing installed yet (run ./install.sh)"
  fi

  if [[ -n $release ]]; then
    set_source_root "$release"
    report "$(check_links)"
    report "$(check_foreign)"
  fi

  set_source_root "$REPO"
  skills="$(repo_skills)"
  while IFS=$'\t' read -r name src; do
    [[ -n $name ]] && report "$(check_skill_layout "$name" "$src")"
  done <<<"$skills"

  [[ -z $(git_repo status --porcelain) ]] ||
    say "note: uncommitted changes are not installed until committed and installed"

  if ((problems)); then
    say "$problems problem(s)"
    return 1
  fi
  say "ok: ${H_IDS[*]}: version $I_VERSION is installed, unmodified, and every skill, subagent and global rules file links into it"
}

case "${1:-}" in
  "") install ;;
  --check) check ;;
  --pre-commit) pre_commit ;;
  *) say "usage: $0 [--check | --pre-commit]" >&2; exit 2 ;;
esac
