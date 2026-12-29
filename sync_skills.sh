#!/usr/bin/env bash
# Synchronize stage-grouped skills from skills/<stage>/<skill-name>/ into
# local coding-agent skill directories, and generate OpenCode slash commands.
# Changes only links into skills/ and commands that it generated; reports conflicts.
# Compatible with macOS bash 3.2.
#
# Usage:
#   sync_skills.sh [--check] [--dry-run] [--stage <stage-name>] [--replace-links]
#   --replace-links  switch your own links with the name of a factory skill to the factory
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")" && pwd -P)"
SKILLS_ROOT="$REPO_ROOT/skills"

# The folders this factory was synced from, so that its links are known after a move.
ROOTS_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/tomorrow-factory/roots"

CHECK_ONLY=0
DRY_RUN=0
REPLACE_LINKS=0
STAGE_FILTER=""

while [ $# -gt 0 ]; do
  case "$1" in
    --check) CHECK_ONLY=1 ;;
    --dry-run) DRY_RUN=1 ;;
    --replace-links) REPLACE_LINKS=1 ;;
    --stage)
      shift
      if [ $# -eq 0 ] || [ -z "$1" ]; then
        printf 'ERROR: --stage requires a stage folder name (e.g. 01-intake)\n' >&2
        exit 2
      fi
      STAGE_FILTER="${STAGE_FILTER}${STAGE_FILTER:+$'\n'}${1}"
      ;;
    -h|--help)
      sed -n '2,9p' "$0"
      exit 0
      ;;
    *)
      printf 'ERROR: unknown option: %s\n' "$1" >&2
      exit 2
      ;;
  esac
  shift
done

TARGETS="
gemini-config:$HOME/.gemini/config/skills
gemini:$HOME/.gemini/skills
claude:$HOME/.claude/skills
cursor:$HOME/.cursor/skills
opencode:$HOME/.config/opencode/skills
"

is_preserved() {
  case "$1" in
    synced|.trash|.antigravity-install-manifest.json|.DS_Store|.git|.|..) return 0 ;;
    *) return 1 ;;
  esac
}

line_in_list() {
  local needle="$1" list="$2" line
  [ -n "$needle" ] || return 1
  [ -n "$list" ] || return 1
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    [ "$line" = "$needle" ] && return 0
  done <<EOF
$list
EOF
  return 1
}

strip_ws() {
  printf '%s' "$1" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'
}

lookup_skill_path() {
  local needle="$1" pair k v
  [ -n "$SKILL_MAP" ] || return 1
  while IFS= read -r pair; do
    [ -n "$pair" ] || continue
    k="${pair%%=*}"
    v="${pair#*=}"
    if [ "$k" = "$needle" ]; then
      printf '%s\n' "$v"
      return 0
    fi
  done <<EOF
$SKILL_MAP
EOF
  return 1
}

discover_skills() {
  local stage_dir stage_name skill_dir skill_name
  ALL_SKILLS=""
  SELECTED_SKILLS=""
  SKILL_MAP=""

  [ -d "$SKILLS_ROOT" ] || return 0

  for stage_dir in "$SKILLS_ROOT"/*; do
    [ -d "$stage_dir" ] || continue
    [ ! -L "$stage_dir" ] || continue
    stage_name="$(basename "$stage_dir")"
    case "$stage_name" in .*) continue ;; esac

    for skill_dir in "$stage_dir"/*; do
      [ -d "$skill_dir" ] || continue
      [ ! -L "$skill_dir" ] || continue
      skill_name="$(basename "$skill_dir")"
      case "$skill_name" in .*) continue ;; esac
      [ -f "$skill_dir/SKILL.md" ] || continue

      if line_in_list "$skill_name" "$ALL_SKILLS"; then
        printf 'ERROR: duplicate skill name "%s" found in %s\n' "$skill_name" "$skill_dir" >&2
        exit 1
      fi

      ALL_SKILLS="${ALL_SKILLS}${ALL_SKILLS:+$'\n'}${skill_name}"
      SKILL_MAP="${SKILL_MAP}${SKILL_MAP:+$'\n'}${skill_name}=${skill_dir}"

      if [ -z "$STAGE_FILTER" ] || line_in_list "$stage_name" "$STAGE_FILTER"; then
        SELECTED_SKILLS="${SELECTED_SKILLS}${SELECTED_SKILLS:+$'\n'}${skill_name}"
      fi
    done
  done
}

load_ignores() {
  local raw clean
  IGNORE_RULES=""
  [ -f "$REPO_ROOT/.sync-ignore" ] || return 0
  while IFS= read -r raw || [ -n "$raw" ]; do
    clean="${raw%%#*}"
    clean="$(strip_ws "$clean")"
    [ -n "$clean" ] || continue
    IGNORE_RULES="${IGNORE_RULES}${IGNORE_RULES:+$'\n'}${clean}"
  done < "$REPO_ROOT/.sync-ignore"
}

is_ignored() {
  local tag="$1" name="$2"
  line_in_list "${tag}:${name}" "$IGNORE_RULES" && return 0
  line_in_list "*:${name}" "$IGNORE_RULES" && return 0
  return 1
}

load_aliases() {
  local raw clean alias_name target_name
  ALIAS_PAIRS=""
  ALL_ALIAS_NAMES=""
  [ -f "$REPO_ROOT/.sync-aliases" ] || return 0
  while IFS= read -r raw || [ -n "$raw" ]; do
    clean="${raw%%#*}"
    clean="$(strip_ws "$clean")"
    [ -n "$clean" ] || continue
    case "$clean" in
      *=*)
        alias_name="$(strip_ws "${clean%%=*}")"
        target_name="$(strip_ws "${clean#*=}")"
        if ! line_in_list "$target_name" "$ALL_SKILLS"; then
          printf 'WARN: alias %s -> %s skipped (canonical skill not present)\n' "$alias_name" "$target_name" >&2
          continue
        fi
        ALL_ALIAS_NAMES="${ALL_ALIAS_NAMES}${ALL_ALIAS_NAMES:+$'\n'}${alias_name}"
        if [ -z "$STAGE_FILTER" ] || line_in_list "$target_name" "$SELECTED_SKILLS"; then
          ALIAS_PAIRS="${ALIAS_PAIRS}${ALIAS_PAIRS:+$'\n'}${alias_name}=${target_name}"
        fi
        ;;
      *)
        printf 'WARN: ignoring malformed .sync-aliases line: %s\n' "$clean" >&2
        ;;
    esac
  done < "$REPO_ROOT/.sync-aliases"
}

OK_COUNT=0
CREATED_COUNT=0
UPDATED_COUNT=0
REMOVED_COUNT=0
ISSUES=0

# is_factory_link <link>: true when it really points into skills/, however the path is
# written, or when its target is missing and was in a former folder of this factory.
is_factory_link() {
  local target parent root
  target="$(readlink "$1")"
  case "$(basename "$target")" in .|..) return 1 ;; esac
  if parent="$(cd "$(dirname "$1")" && cd "$(dirname "$target")" 2>/dev/null && pwd -P)"; then
    target="$parent/$(basename "$target")"
  else
    case "/$target/" in */../*) return 1 ;; esac
  fi
  case "$target" in "$SKILLS_ROOT"/*|"$REPO_ROOT/scripts/factory") return 0 ;; esac
  [ ! -e "$1" ] && [ -f "$ROOTS_FILE" ] || return 1
  while IFS= read -r root; do
    [ -n "$root" ] || continue
    case "$target" in "$root"/skills/*|"$root/scripts/factory") return 0 ;; esac
  done < "$ROOTS_FILE"
  return 1
}

ensure_link() {
  local tag="$1" dir="$2" link_name="$3" desired="$4"
  local dest="$dir/$link_name" cur=""
  if [ -L "$dest" ]; then
    cur="$(readlink "$dest")"
    if [ "$cur" = "$desired" ]; then
      OK_COUNT=$((OK_COUNT + 1))
    elif [ "$REPLACE_LINKS" = 0 ] && ! is_factory_link "$dest"; then
      printf 'CONFLICT (%s): kept your link %s -> %s (use --replace-links to switch it to the factory)\n' "$tag" "$dest" "$cur" >&2
      ISSUES=$((ISSUES + 1))
    elif [ "$CHECK_ONLY" = 1 ]; then
      printf 'DRIFT (%s): %s -> %s (expected %s)\n' "$tag" "$dest" "$cur" "$desired" >&2
      ISSUES=$((ISSUES + 1))
    elif [ "$DRY_RUN" = 1 ]; then
      printf 'WOULD UPDATE (%s): %s -> %s\n' "$tag" "$dest" "$desired"
      UPDATED_COUNT=$((UPDATED_COUNT + 1))
    else
      ln -sfn "$desired" "$dest"
      printf 'UPDATED (%s): %s -> %s\n' "$tag" "$dest" "$desired"
      UPDATED_COUNT=$((UPDATED_COUNT + 1))
    fi
  elif [ -e "$dest" ]; then
    printf 'UNMANAGED (%s): %s (real file/directory blocks symlink)\n' "$tag" "$dest" >&2
    ISSUES=$((ISSUES + 1))
  else
    if [ "$CHECK_ONLY" = 1 ]; then
      printf 'MISSING (%s): %s -> %s\n' "$tag" "$dest" "$desired" >&2
      ISSUES=$((ISSUES + 1))
    elif [ "$DRY_RUN" = 1 ]; then
      printf 'WOULD LINK (%s): %s -> %s\n' "$tag" "$dest" "$desired"
      CREATED_COUNT=$((CREATED_COUNT + 1))
    else
      ln -s "$desired" "$dest"
      printf 'LINKED (%s): %s -> %s\n' "$tag" "$dest" "$desired"
      CREATED_COUNT=$((CREATED_COUNT + 1))
    fi
  fi
}

cleanup_stale_links() {
  local tag="$1" dir="$2" item base target expected=0
  [ -d "$dir" ] || return 0
  for item in "$dir"/* "$dir"/.*; do
    [ -L "$item" ] || continue
    base="$(basename "$item")"
    is_preserved "$base" && continue

    expected=0
    if ! is_ignored "$tag" "$base"; then
      if line_in_list "$base" "$ALL_SKILLS" || line_in_list "$base" "$ALL_ALIAS_NAMES"; then
        expected=1
      fi
    fi
    [ "$expected" = 1 ] && continue

    target="$(readlink "$item")"
    is_factory_link "$item" || continue

    if [ "$CHECK_ONLY" = 1 ]; then
      printf 'STALE (%s): %s -> %s\n' "$tag" "$item" "$target" >&2
      ISSUES=$((ISSUES + 1))
    elif [ "$DRY_RUN" = 1 ]; then
      printf 'WOULD REMOVE stale (%s): %s -> %s\n' "$tag" "$item" "$target"
      REMOVED_COUNT=$((REMOVED_COUNT + 1))
    else
      rm "$item"
      printf 'REMOVED stale (%s): %s -> %s\n' "$tag" "$item" "$target"
      REMOVED_COUNT=$((REMOVED_COUNT + 1))
    fi
  done
}

discover_skills
load_ignores
load_aliases
if [ "$CHECK_ONLY" = 0 ] && [ "$DRY_RUN" = 0 ] && ! grep -qxF "$REPO_ROOT" "$ROOTS_FILE" 2>/dev/null; then
  mkdir -p "$(dirname "$ROOTS_FILE")"
  printf '%s\n' "$REPO_ROOT" >> "$ROOTS_FILE"
fi

while IFS= read -r entry; do
  [ -n "$entry" ] || continue
  tag="${entry%%:*}"
  dir="${entry#*:}"

  if [ ! -d "$dir" ]; then
    if [ "$CHECK_ONLY" = 1 ]; then
      printf 'MISSING DIR (%s): %s\n' "$tag" "$dir" >&2
      ISSUES=$((ISSUES + 1))
      continue
    elif [ "$DRY_RUN" = 1 ]; then
      printf 'WOULD MKDIR (%s): %s\n' "$tag" "$dir"
      continue
    else
      mkdir -p "$dir"
    fi
  fi

  while IFS= read -r skill; do
    [ -n "$skill" ] || continue
    is_ignored "$tag" "$skill" && continue
    skill_path="$(lookup_skill_path "$skill")"
    ensure_link "$tag" "$dir" "$skill" "$skill_path"
  done <<EOF
$SELECTED_SKILLS
EOF

  while IFS= read -r pair; do
    [ -n "$pair" ] || continue
    alias_name="${pair%%=*}"
    target_name="${pair#*=}"
    is_ignored "$tag" "$alias_name" && continue
    skill_path="$(lookup_skill_path "$target_name")"
    ensure_link "$tag" "$dir" "$alias_name" "$skill_path"
  done <<EOF
$ALIAS_PAIRS
EOF

  cleanup_stale_links "$tag" "$dir"
done <<EOF
$TARGETS
EOF

sync_opencode_commands() {
  local cmd_dir="$HOME/.config/opencode/commands"
  local manifest="$cmd_dir/.generated-from-skills"
  local names="" all_names="" pair alias_name
  while IFS= read -r alias_name; do
    [ -n "$alias_name" ] || continue
    is_ignored opencode "$alias_name" || all_names="${all_names}${all_names:+$'\n'}${alias_name}"
  done <<EOF
$ALL_SKILLS
$ALL_ALIAS_NAMES
EOF
  while IFS= read -r alias_name; do
    [ -n "$alias_name" ] || continue
    is_ignored opencode "$alias_name" || names="${names}${names:+$'\n'}${alias_name}"
  done <<EOF
$SELECTED_SKILLS
EOF
  while IFS= read -r pair; do
    [ -n "$pair" ] || continue
    alias_name="${pair%%=*}"
    is_ignored opencode "$alias_name" && continue
    names="${names}${names:+$'\n'}${alias_name}"
  done <<EOF
$ALIAS_PAIRS
EOF

  if [ "$CHECK_ONLY" != 1 ] && [ "$DRY_RUN" != 1 ]; then
    mkdir -p "$cmd_dir"
  elif [ ! -d "$cmd_dir" ] && [ "$CHECK_ONLY" = 1 ]; then
    printf 'MISSING DIR (opencode-commands): %s\n' "$cmd_dir" >&2
    ISSUES=$((ISSUES + 1))
  fi

  local cmd_summary cmd_status=0
  cmd_summary="$(
  OC_CMD_NAMES="$names" \
  OC_CMD_ALL="$all_names" \
  OC_CMD_DIR="$cmd_dir" \
  OC_CMD_SKILL_MAP="$SKILL_MAP" \
  OC_CMD_ALIASES="$ALIAS_PAIRS" \
  OC_CMD_CHECK="$CHECK_ONLY" \
  OC_CMD_DRY="$DRY_RUN" \
  OC_CMD_MANIFEST="$manifest" \
  /usr/bin/python3 - <<'PY'
import json
import os
import sys

names = [n for n in os.environ.get("OC_CMD_NAMES", "").splitlines() if n]
# Commands of skills outside --stage are left as they are.
all_names = {n for n in os.environ.get("OC_CMD_ALL", "").splitlines() if n}
skill_map = {}
for pair in os.environ.get("OC_CMD_SKILL_MAP", "").splitlines():
    if "=" in pair:
        name, path = pair.split("=", 1)
        skill_map[name.strip()] = path.strip()

aliases = {}
for pair in os.environ.get("OC_CMD_ALIASES", "").splitlines():
    if "=" in pair:
        alias, target = pair.split("=", 1)
        aliases[alias.strip()] = target.strip()

cmd_dir = os.environ["OC_CMD_DIR"]
manifest_path = os.environ["OC_CMD_MANIFEST"]
check = os.environ.get("OC_CMD_CHECK") == "1"
dry = os.environ.get("OC_CMD_DRY") == "1"
reserved = {"init", "review", "goal", "automation"}


def skill_path(name):
    target = aliases.get(name, name)
    base_dir = skill_map.get(target, "")
    return os.path.join(base_dir, "SKILL.md") if base_dir else ""


def description(path):
    try:
        with open(path, encoding="utf-8") as fh:
            lines = fh.read().splitlines()
    except OSError:
        return ""
    if not lines or lines[0].strip() != "---":
        return ""
    fm = []
    for line in lines[1:]:
        if line.strip() == "---":
            break
        fm.append(line)
    i = 0
    while i < len(fm):
        line = fm[i]
        if line.startswith("description:"):
            rest = line[len("description:"):].strip()
            if rest in (">-", ">", "|-", "|"):
                block = []
                i += 1
                while i < len(fm) and (fm[i][:1] in (" ", "\t") or fm[i] == ""):
                    block.append(fm[i].strip())
                    i += 1
                return " ".join(part for part in block if part)
            if len(rest) >= 2 and rest[0] == rest[-1] and rest[0] in ("'", '"'):
                return rest[1:-1]
            return rest
        i += 1
    return ""


def shorten(text):
    text = " ".join(text.split())
    if len(text) <= 180:
        return text
    cut = text[:180]
    dot = cut.rfind(". ")
    if dot > 60:
        return cut[: dot + 1]
    return cut.rstrip() + "..."


def is_generated(name, text):
    return "Load the `%s` skill with the skill tool and follow it exactly.\n" % name in text


def render(name, desc):
    return (
        "---\n"
        "description: %s\n"
        "---\n\n"
        "Load the `%s` skill with the skill tool and follow it exactly.\n"
        "$ARGUMENTS\n" % (json.dumps(shorten(desc) or name), name)
    )


wanted = {}
for name in names:
    if name in reserved:
        print("WARN (opencode-commands): skipping %s (built-in command)" % name, file=sys.stderr)
        continue
    path = skill_path(name)
    if not path or not os.path.isfile(path):
        print("WARN (opencode-commands): %s has no SKILL.md" % name, file=sys.stderr)
        continue
    wanted[name] = render(name, description(path))

issues = 0
kept = []
created = updated = removed = ok = 0
previous = []
if os.path.isfile(manifest_path):
    with open(manifest_path, encoding="utf-8") as fh:
        previous = [n for n in fh.read().splitlines() if n]

for name, content in sorted(wanted.items()):
    dest = os.path.join(cmd_dir, name + ".md")
    current = ""
    if os.path.lexists(dest):
        try:
            with open(dest, encoding="utf-8") as fh:
                current = fh.read()
        except (OSError, UnicodeDecodeError):
            pass
        if not is_generated(name, current):
            print("CONFLICT (opencode-commands): kept your own %s" % dest, file=sys.stderr)
            issues += 1
            kept.append(name)
            continue
    if current == content:
        ok += 1
        continue
    if check:
        kind = "DRIFT" if current else "MISSING"
        print("%s (opencode-commands): %s" % (kind, dest), file=sys.stderr)
        issues += 1
    elif dry:
        print("%s (opencode-commands): %s" % ("WOULD UPDATE" if current else "WOULD WRITE", dest))
        if current:
            updated += 1
        else:
            created += 1
    else:
        os.makedirs(cmd_dir, exist_ok=True)
        with open(dest, "w", encoding="utf-8") as fh:
            fh.write(content)
        print("%s (opencode-commands): %s" % ("UPDATED" if current else "WROTE", dest))
        if current:
            updated += 1
        else:
            created += 1

kept_entries = []
for name in previous:
    if name in wanted:
        continue
    if name in all_names and name not in reserved:
        kept_entries.append(name)
        continue
    dest = os.path.join(cmd_dir, name + ".md")
    if not os.path.isfile(dest):
        continue
    with open(dest, encoding="utf-8") as fh:
        body = fh.read()
    if not is_generated(name, body):
        print("UNMANAGED (opencode-commands): %s" % dest, file=sys.stderr)
        issues += 1
        continue
    if check:
        print("STALE (opencode-commands): %s" % dest, file=sys.stderr)
        issues += 1
    elif dry:
        print("WOULD REMOVE stale (opencode-commands): %s" % dest)
        removed += 1
    else:
        os.remove(dest)
        print("REMOVED stale (opencode-commands): %s" % dest)
        removed += 1

if not check and not dry:
    os.makedirs(cmd_dir, exist_ok=True)
    with open(manifest_path, "w", encoding="utf-8") as fh:
        fh.writelines(name + "\n" for name in sorted((set(wanted) - set(kept)) | set(kept_entries)))

print("COMMANDS ok=%d created=%d updated=%d removed=%d issues=%d" % (ok, created, updated, removed, issues))
sys.exit(1 if issues else 0)
PY
)" || cmd_status=$?
  printf '%s\n' "$cmd_summary"
  local cmd_issues
  cmd_issues="$(printf '%s\n' "$cmd_summary" | sed -n 's/.*issues=\([0-9][0-9]*\).*/\1/p')"
  if [ -n "$cmd_issues" ]; then
    ISSUES=$((ISSUES + cmd_issues))
  elif [ "$cmd_status" != 0 ]; then
    ISSUES=$((ISSUES + 1))
  fi
}

sync_factory_cli() {
  local bin_dir="${FACTORY_BIN_DIR:-$HOME/.local/bin}"
  local src="$REPO_ROOT/scripts/factory"
  if [ ! -f "$src" ]; then
    printf 'WARN (factory-cli): missing %s\n' "$src" >&2
    return 0
  fi
  if [ ! -d "$bin_dir" ]; then
    if [ "$CHECK_ONLY" = 1 ]; then
      printf 'MISSING DIR (factory-cli): %s\n' "$bin_dir" >&2
      ISSUES=$((ISSUES + 1))
      return 0
    elif [ "$DRY_RUN" = 1 ]; then
      printf 'WOULD MKDIR (factory-cli): %s\n' "$bin_dir"
      printf 'WOULD LINK (factory-cli): %s/factory -> %s\n' "$bin_dir" "$src"
      CREATED_COUNT=$((CREATED_COUNT + 1))
      return 0
    else
      mkdir -p "$bin_dir"
    fi
  fi
  ensure_link "factory-cli" "$bin_dir" "factory" "$src"
}

sync_opencode_commands
sync_factory_cli

if [ "$CHECK_ONLY" = 1 ]; then
  if [ "$ISSUES" = 0 ]; then
    printf 'CHECK OK (%d symlinks verified across 5 agent roots)\n' "$OK_COUNT"
    exit 0
  else
    printf 'CHECK FAILED: %d issue(s) found (%d symlinks OK)\n' "$ISSUES" "$OK_COUNT" >&2
    exit 1
  fi
fi

LABEL="SYNC OK"
[ "$DRY_RUN" = 1 ] && LABEL="DRY-RUN"
if [ "$ISSUES" -gt 0 ]; then
  printf '%s (with %d unmanaged/conflict warning(s)): ok=%d created=%d updated=%d removed=%d\n' \
    "$LABEL" "$ISSUES" "$OK_COUNT" "$CREATED_COUNT" "$UPDATED_COUNT" "$REMOVED_COUNT" >&2
  exit 1
fi
printf '%s: ok=%d created=%d updated=%d removed=%d\n' \
  "$LABEL" "$OK_COUNT" "$CREATED_COUNT" "$UPDATED_COUNT" "$REMOVED_COUNT"
