#!/bin/sh
# Opt-in Claude Code Stop hook: run scripts/check.sh when the session ends with
# uncommitted changes. Set CHECK_ON_STOP=1 to enable it. Exit 2 blocks the stop
# and feeds the end of the failing output back to Claude.
set -u

input=$(cat)

[ "${CHECK_ON_STOP:-}" = 1 ] || exit 0

# Already continuing after a blocked stop: do not loop.
if printf '%s' "$input" | grep -Eq '"stop_hook_active"[[:space:]]*:[[:space:]]*true'; then
  exit 0
fi

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
root=$(CDPATH='' cd -- "$here/.." && pwd)

# Clean tree (staged, unstaged and untracked): nothing to check.
[ -n "$(git -C "$root" status --porcelain 2>/dev/null)" ] || exit 0

if out=$("$here/check.sh" 2>&1); then
  exit 0
fi
printf '%s\n' "$out" | tail -n 40 >&2
exit 2
