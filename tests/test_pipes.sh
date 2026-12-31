#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
# grep -q stops at the first match. In a pipe, the command before it can then fail, and pipefail
# turns the match into "not found". Use grep -q … <<< "$text" instead.
PATTERN='\|[[:space:]]*[ef]?grep([[:space:]]+-[-A-Za-z=]+)*[[:space:]]+(-[A-Za-z]*q|--quiet|--silent)'
for line in 'echo x | grep -q x' 'x | grep -Eq "a"' 'x | egrep -i -q a' 'x |grep --quiet a'; do ok "found: $line" grep -qE "$PATTERN" <<< "$line"; done
for line in 'grep -q x <<< "$y"' 'x | grep -E q' 'a || grep -q b file'; do ok "allowed: $line" test -z "$(sed 's/||/OR/g' <<< "$line" | grep -E "$PATTERN")"; done
cd "$ROOT" || exit 1
bad=""
while IFS= read -r file; do
  hits="$(sed 's/||/OR/g; s/^[[:space:]]*#.*//' "$file" | grep -nE "$PATTERN" | sed "s#^#$file:#")"
  [ -z "$hits" ] || bad="$bad$hits
"
done <<< "$(git ls-files '*.sh' scripts/factory | grep -v '^tests/test_pipes.sh$')"
eq "no pipe into grep -q" "$bad" ""
finish
