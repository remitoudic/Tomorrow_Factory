#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
# grep -q stops at the first match, and GNU grep also does when its output goes to /dev/null. In a
# pipe, the command before it can then fail, and pipefail turns the match into "not found".
# Use grep -q … <<< "$text" instead.
# scan <file>: the pipes into such a grep. A command can continue on the next line.
scan() {
  python3 -I - "$1" <<'PY'
import re, sys
text = re.sub(r"(?m)^\s*#.*$", "", open(sys.argv[1], encoding="utf-8").read())
text = re.sub(r"\\\n|(?<=\|)[ \t]*\n", " ", text)
for call in re.findall(r"(?<!\|)\|&?\s*((?:[A-Z_]+=\S*\s+|command\s+)*[ef]?grep\b[^|;\n]*)", text):
    words = re.sub(r"'[^']*'|\"[^\"]*\"", "X", call)
    if re.search(r"\s(-[A-Za-z]*q[A-Za-z]*|--quiet|--silent)\b|(?<!2)>\s*/dev/null", words):
        print(sys.argv[1] + ": | " + call.strip())
PY
}
check() { printf '%s\n' "$1" > "$TMP/line.sh"; scan "$TMP/line.sh"; }
for line in 'echo x | grep -q x' 'x | grep -Eq "a|b"' 'x | egrep -i -q a' 'x |grep --quiet a' "x | grep 'a' -q" 'x | grep -e a -q' 'x | grep a >/dev/null' $'x |\n  grep -q a' $'x \\\n  | grep -q a' 'x | LC_ALL=C grep -q a'; do
  ok "found: ${line//$'\n'/ }" test -n "$(check "$line")"
done
for line in 'grep -q x <<< "$y"' 'x | grep -E q' 'a || grep -q b file' 'x | grep "a -q b"' 'x | grep a 2>/dev/null' '# x | grep -q a'; do eq "allowed: $line" "$(check "$line")" ""; done
cd "$ROOT" || exit 1
files="$(git ls-files '*.sh' scripts/factory | grep -v '^tests/test_pipes.sh$')"
has "the scripts of the skills are checked" "$files" "skills/04-ship/issue-solving/scripts/wt_state.sh"
eq "no pipe into a grep that stops early" "$(while IFS= read -r file; do scan "$file"; done <<< "$files")" ""
finish
