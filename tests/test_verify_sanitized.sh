#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
# The scanner checks the repository it is in, so give it a small one.
R="$TMP/repo"; mkdir -p "$R/scripts"; cp "$ROOT/scripts/verify_sanitized.sh" "$R/scripts/"
scan() { printf 'first line\nvalue = "%s" # note\n' "$1" > "$R/scratch.txt"; out="$("$R/scripts/verify_sanitized.sh" 2>&1)"; rc=$?; }

# Built from parts, so that this file does not contain anything that looks like a key.
A="aB3dE5gH7jK9mN1pQ3sT5vW7"; S="s""k-"; X="xo""x"
found() {
  scan "$3"
  eq "$1: fails" "$rc" 1
  has "$1: file, line, and type" "$out" "scratch.txt:2 [$2] [REDACTED]"
  hasnt "$1: value is not printed" "$out" "$4"
  hasnt "$1: rest of the line is not printed" "$out" "note"
}
found "Anthropic key" api-secret-sk "${S}ant-api03-$A-${A}_x" "$A"
found "OpenAI project key" api-secret-sk "${S}proj-${A}_$A" "$A"
found "OpenAI key without a second prefix" api-secret-sk "$S$A" "$A"
found "other key with underscores" api-secret-sk "${S}team_$A-$A" "$A"
found "key after an escaped line break" api-secret-sk "KEY=\\\\n${S}ant-api03-$A" "$A"
found "short random key with hyphens" api-secret-sk "${S}aB3-dE5gH7-K9mN1p_QsTv" "dE5gH7"
found "GitHub token after an escaped line break" github-token "K=\\\\ngh""p_$A" "$A"
found "Stripe key" stripe-key "s""k_live_$A" "$A"
found "Google API key" google-api-key "AI""za${A}_bC-dE5fG7h" "$A"
found "Slack bot token" slack-token "${X}b-1234567890-$A" "$A"
found "Slack app token" slack-token "xa""pp-1-A0123-$A" "$A"
found "Slack webhook" slack-webhook "https://hooks.slack"".com/services/T0123/B0123/$A" "$A"
found "GitHub token" github-token "gh""p_$A" "$A"
found "AWS key" aws-access-key "AK""IAABCDEFGHIJKLMNOP" "ABCDEFGHIJ"
found "public IP address" public-ipv4 "8.8"".8.8" "8.8"".8.8"
found "email address" personal-email "someone@gmail"".com" "someone"

for text in "task-management-for-very-large-teams-2026" "ask-someone-who-knows-the-answer" "risk-based-testing-in-large-projects" \
  "${S}test-driven-development" "${S}ant-colony-optimization-2026" "${S}build-2026-release-notes-final-v2" "${X}o-see-you-later" \
  "${S}learn-pipelines-and-other-long-names" "disk-0123456789-0123456789-0123456789"; do
  scan "$text"; eq "ordinary text '$text': accepted" "$rc" 0
done
printf 'gitdir: /%s/someone/app/.git/worktrees/wt-1\n' Users > "$R/.git"
scan "nothing"; eq "git worktree: its .git file is not scanned" "$rc" 0
finish
