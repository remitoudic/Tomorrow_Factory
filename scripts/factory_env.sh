#!/usr/bin/env bash
# Shared environment loader for Tomorrow Factory scripts.
# Compatible with macOS bash 3.2. Intended to be sourced by factory scripts.

factory_say() {
  printf '%s\n' "$*"
}

factory_warn() {
  printf 'WARN: %s\n' "$*" >&2
}

factory_die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

# factory_main_checkout <dir>: the real path of the main checkout that <dir> belongs
# to. <dir> can be the checkout, a subfolder, one of its worktrees, or a symlink.
# Fails outside git, and when git does not know where the main checkout is.
factory_main_checkout() {
  local dir="$1" git_dir common top
  common="$(git -C "$dir" rev-parse --git-common-dir 2>/dev/null)" || return 1
  common="$(cd "$dir" && cd "$common" && pwd -P)" || return 1
  git_dir="$(cd "$dir" && cd "$(git rev-parse --git-dir)" && pwd -P)" || return 1
  top="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" && top="$(cd "$top" && pwd -P)"
  # Already in the main checkout, or in a worktree of a bare repository, which has none.
  if [ -n "$top" ] && { [ "$git_dir" = "$common" ] || [ "$(git --git-dir="$common" config --bool core.bare)" = true ]; }; then
    printf '%s\n' "$top"
    return 0
  fi
  # A submodule keeps its git data elsewhere and records its folder.
  top="$(git --git-dir="$common" config core.worktree)" && { (cd "$common" && cd "$top" && pwd -P); return; }
  case "$common" in
    */.git) printf '%s\n' "${common%/.git}" ;;
    *) return 1 ;;
  esac
}

# factory_state_dir <main checkout>: the state folder of this repository. The name has a
# checksum of the path, because two repositories can have the same folder name.
factory_state_dir() {
  local name
  name="$(printf '%s' "$(basename "$1")" | LC_ALL=C tr -c 'A-Za-z0-9_-' '-')"
  printf '%s/%s-%s\n' "$FACTORY_STATE_ROOT" "$name" "$(printf '%s' "$1" | cksum | cut -d ' ' -f 1)"
}

factory_resolve_main_repo() {
  local dir="${FACTORY_MAIN_REPO:-}"
  { [ -n "$dir" ] && [ -d "$dir" ]; } || dir="."
  factory_main_checkout "$dir" && return 0
  ! git -C "$dir" rev-parse --git-dir >/dev/null 2>&1 || factory_die "cannot find the main checkout of $dir; pass it with --repo"
  (cd "$dir" && pwd -P)
}

# factory_load_env [<repo>]: an explicit <repo> always wins over an inherited
# FACTORY_MAIN_REPO, FACTORY_CONFIG_FILE, and the current directory.
factory_load_env() {
  local repo_dir="${1:-}"
  local cfg_file=""

  # These would redirect cd and git to another folder or repository.
  unset CDPATH GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR

  if [ -n "$repo_dir" ]; then
    [ -d "$repo_dir" ] || factory_die "repo directory not found: $repo_dir"
    repo_dir="$(factory_main_checkout "$repo_dir")" || factory_die "not inside a git repository, or its main checkout is unknown: $1"
    if [ -n "${FACTORY_CONFIG_FILE:-}" ]; then
      factory_warn "ignoring FACTORY_CONFIG_FILE, because --repo uses the settings in $repo_dir"
      unset FACTORY_CONFIG_FILE
    fi
  else
    repo_dir="$(factory_resolve_main_repo)" || exit 1
  fi
  export FACTORY_MAIN_REPO="$repo_dir"

  # The env file of a worktree exports two settings of its repository. Drop them when
  # this shell sourced the file of another repository.
  if [ -n "${FACTORY_ENV_REPO:-}" ] && [ "$FACTORY_ENV_REPO" != "$repo_dir" ]; then
    unset FACTORY_ENV_REPO FACTORY_DEFAULT_BRANCH FACTORY_SPEC_DIR
  fi

  if [ -n "${FACTORY_CONFIG_FILE:-}" ] && [ -f "${FACTORY_CONFIG_FILE}" ]; then
    cfg_file="${FACTORY_CONFIG_FILE}"
  elif [ -f "${repo_dir}/factory.config.env" ]; then
    cfg_file="${repo_dir}/factory.config.env"
  fi

  if [ -n "$cfg_file" ]; then
    local line key val rest lineno=0
    while IFS= read -r line || [ -n "$line" ]; do
      lineno=$((lineno + 1))
      line="$(printf '%s' "$line" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
      case "$line" in
        ""|\#*) continue ;;
        export[[:space:]]*)
          line="${line#export}"
          line="$(printf '%s' "$line" | sed -e 's/^[[:space:]]*//')"
          ;;
      esac
      case "$line" in
        *=*)
          key="${line%%=*}"
          val="${line#*=}"
          key="$(printf '%s' "$key" | sed -e 's/[[:space:]]*$//')"
          val="$(printf '%s' "$val" | sed -e 's/^[[:space:]]*//')"
          case "$key" in
            ""|[0-9]*|*[!A-Za-z0-9_]*)
              factory_warn "${cfg_file}:${lineno}: ignoring invalid setting name '${key}'"
              continue
              ;;
          esac
          case "$val" in
            \"*)
              rest="${val#\"}"
              case "$rest" in
                *\"*) val="${rest%%\"*}" ;;
                *)
                  factory_warn "${cfg_file}:${lineno}: unterminated double quote for '${key}'"
                  val="$rest"
                  ;;
              esac
              ;;
            \'*)
              rest="${val#\'}"
              case "$rest" in
                *\'*) val="${rest%%\'*}" ;;
                *)
                  factory_warn "${cfg_file}:${lineno}: unterminated single quote for '${key}'"
                  val="$rest"
                  ;;
              esac
              ;;
            \#*)
              val=""
              ;;
            *)
              val="$(printf '%s' "$val" | sed -e 's/[[:space:]][[:space:]]*#.*$//' -e 's/[[:space:]]*$//')"
              ;;
          esac
          # Preserve explicit exported environment overrides without using eval
          if ! printenv "$key" >/dev/null 2>&1; then
            export "$key=$val"
          fi
          ;;
      esac
    done < "$cfg_file"
  fi

  export FACTORY_DEFAULT_BRANCH="${FACTORY_DEFAULT_BRANCH:-main}"
  export FACTORY_SPEC_DIR="${FACTORY_SPEC_DIR:-docs/features}"
  export FACTORY_WORKTREE_ROOT="${FACTORY_WORKTREE_ROOT:-..}"
  export FACTORY_WORKTREE_PREFIX="${FACTORY_WORKTREE_PREFIX:-wt}"
  export FACTORY_STATE_ROOT="${FACTORY_STATE_ROOT:-${XDG_CACHE_HOME:-$HOME/.cache}/code-factory-wt}"
  FACTORY_REPO_STATE="$(factory_state_dir "$FACTORY_MAIN_REPO")"
  export FACTORY_REPO_STATE
  export FACTORY_REPORT_LOCALE="${FACTORY_REPORT_LOCALE:-en}"
}
