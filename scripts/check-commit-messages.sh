#!/bin/sh
# Fail if commit subjects are not Conventional Commits.
# Usage: check-commit-messages.sh --file <message-file>
#        check-commit-messages.sh <git log revision args>, e.g. origin/main..HEAD
set -eu

types='(feat|fix|docs|chore|refactor|test|style|ci)'
valid="^${types}(\\([a-z0-9._/-]+\\))?!?: .*[^[:space:]]"
skipped='^(fixup! |squash! |amend! |Merge |Revert "|Reapply ")'

is_ok() {
  printf '%s\n' "$1" | grep -Eq "$skipped" && return 0
  printf '%s\n' "$1" | grep -Eq "$valid"
}

explain() {
  echo "Expected: <type>(<scope>): <description>" >&2
  echo "Allowed types: feat, fix, docs, chore, refactor, test, style, ci" >&2
  echo "Example: fix(api): handle null response from upstream" >&2
}

if [ "${1:-}" = --file ]; then
  subject=$(grep -Ev '^#|^[[:space:]]*$' "$2" | sed -n 1p || true)
  [ -z "$subject" ] && exit 0
  is_ok "$subject" && exit 0
  echo "Invalid commit message subject: $subject" >&2
  explain
  exit 1
fi

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
# Run git on its own so a bad range or repo fails the check instead of passing.
log=$(git -C "$root" log --format='%h %s' "$@")
found=$(printf '%s\n' "$log" | while read -r sha subject; do
  [ -z "$sha" ] && continue
  is_ok "$subject" || printf '%s %s\n' "$sha" "$subject"
done)
[ -z "$found" ] && exit 0

echo "Commits without a Conventional Commits subject:" >&2
echo "$found" | sed 's/^/  /' >&2
explain
exit 1
