#!/usr/bin/env bash
# Shared environment loader for Remus007_Code_Factory scripts.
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

factory_resolve_main_repo() {
  local hint="${1:-}"
  if [ -n "$hint" ] && [ -d "$hint" ]; then
    (cd "$hint" && pwd)
    return 0
  fi
  if [ -n "${FACTORY_MAIN_REPO:-}" ] && [ -d "${FACTORY_MAIN_REPO}" ]; then
    (cd "${FACTORY_MAIN_REPO}" && pwd)
    return 0
  fi
  if git rev-parse --show-toplevel >/dev/null 2>&1; then
    local common_dir
    common_dir="$(git rev-parse --git-common-dir 2>/dev/null || true)"
    if [ -n "$common_dir" ] && [ "$common_dir" != ".git" ] && [ -d "$common_dir" ]; then
      (cd "$common_dir/.." && pwd)
      return 0
    fi
    git rev-parse --show-toplevel
    return 0
  fi
  pwd
}

# factory_load_env [<repo>]: an explicit <repo> always wins over an inherited
# FACTORY_MAIN_REPO and the current directory.
factory_load_env() {
  local repo_dir="${1:-}"
  local cfg_file=""

  if [ -n "$repo_dir" ]; then
    [ -d "$repo_dir" ] || factory_die "repo directory not found: $repo_dir"
    repo_dir="$(cd "$repo_dir" && pwd)"
    export FACTORY_MAIN_REPO="$repo_dir"
  else
    repo_dir="$(factory_resolve_main_repo)"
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

  export FACTORY_MAIN_REPO="${FACTORY_MAIN_REPO:-$repo_dir}"
  export FACTORY_DEFAULT_BRANCH="${FACTORY_DEFAULT_BRANCH:-main}"
  export FACTORY_SPEC_DIR="${FACTORY_SPEC_DIR:-docs/features}"
  export FACTORY_WORKTREE_ROOT="${FACTORY_WORKTREE_ROOT:-..}"
  export FACTORY_WORKTREE_PREFIX="${FACTORY_WORKTREE_PREFIX:-wt}"
  export FACTORY_STATE_ROOT="${FACTORY_STATE_ROOT:-${XDG_CACHE_HOME:-$HOME/.cache}/code-factory-wt}"
  export FACTORY_REPORT_LOCALE="${FACTORY_REPORT_LOCALE:-en}"
}
