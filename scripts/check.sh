#!/bin/sh
# Run every repo check: shellcheck, the generated-files check and the bats suite.
# Used by CI and, opt-in, by the Claude Code Stop hook (scripts/stop-check.sh).
set -eu

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"

shellcheck scripts/*.sh .githooks/*
scripts/sync-agent-files.sh --check
bats test
