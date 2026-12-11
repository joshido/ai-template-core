#!/usr/bin/env bats
# Tests for scripts/check.sh (single entry point for the repo checks) and
# scripts/stop-check.sh (opt-in Claude Code Stop hook). The external tools are
# stubbed through PATH so the suite stays fast and never runs itself.

load test_helper

setup() {
  make_repo
  make_synced_repo_hooks
  STUBS="$BATS_TEST_TMPDIR/stubs"
  LOG="$BATS_TEST_TMPDIR/calls.log"
  mkdir -p "$STUBS"
  : > "$LOG"
  make_stub shellcheck
  make_stub bats
}

# Fake tool: logs "<name> cwd=<dir> <args>" and exits with $STUB_<NAME>_STATUS
# (default 0), printing $STUB_<NAME>_OUT first when set.
make_stub() { # $1 = tool name
  local up
  up=$(printf '%s' "$1" | tr '[:lower:]' '[:upper:]')
  cat > "$STUBS/$1" <<STUB
#!/bin/sh
echo "$1 cwd=\$(pwd -P) \$*" >> "$LOG"
[ -z "\${STUB_${up}_OUT:-}" ] || echo "\$STUB_${up}_OUT"
exit "\${STUB_${up}_STATUS:-0}"
STUB
  chmod +x "$STUBS/$1"
}

# Run scripts/check.sh of $REPO from an unrelated cwd, with stubbed tools.
check_run() {
  run --separate-stderr env -C / PATH="$STUBS:$PATH" sh "$REPO/scripts/check.sh"
}

# --- scripts/check.sh ---------------------------------------------------------

@test "given every check passing, when running check.sh from another directory, then it exits 0 and runs shellcheck, the sync check and bats from the repo root" {
  check_run
  [ "$status" -eq 0 ]
  repo_real=$(cd "$REPO" && pwd -P)
  grep -q "^shellcheck cwd=$repo_real .*scripts/check.sh" "$LOG"
  grep -q "^shellcheck cwd=$repo_real .*scripts/sync-agent-files.sh" "$LOG"
  grep -q "^shellcheck cwd=$repo_real .*\.githooks/pre-push" "$LOG"
  grep -q "^bats cwd=$repo_real test$" "$LOG"
}

@test "given shellcheck failing, when running check.sh, then it exits non-zero and shows the shellcheck output" {
  check_run
  [ "$status" -eq 0 ]
  STUB_SHELLCHECK_STATUS=1 STUB_SHELLCHECK_OUT="SC9999 boom in script" check_run
  [ "$status" -ne 0 ]
  [[ "$output$stderr" == *"SC9999 boom in script"* ]]
}

@test "given bats failing, when running check.sh, then it exits non-zero and shows the bats output" {
  check_run
  [ "$status" -eq 0 ]
  STUB_BATS_STATUS=1 STUB_BATS_OUT="not ok 1 some failing test" check_run
  [ "$status" -ne 0 ]
  [[ "$output$stderr" == *"not ok 1 some failing test"* ]]
}

@test "given generated files out of sync, when running check.sh, then it exits non-zero" {
  check_run
  [ "$status" -eq 0 ]
  echo "stale" >> "$REPO/.agents/agents/alpha.md"
  check_run
  [ "$status" -ne 0 ]
}

# --- scripts/stop-check.sh ----------------------------------------------------

# Replace check.sh in $REPO with a stub that logs a call and exits with
# $FAKE_CHECK_STATUS; commit it so the working tree starts clean.
install_fake_check() {
  cat > "$REPO/scripts/check.sh" <<FAKE
#!/bin/sh
echo "check.sh ran" >> "$LOG"
if [ "\${FAKE_CHECK_STATUS:-0}" != 0 ]; then
  i=0
  while [ \$i -lt 300 ]; do echo "noise line \$i"; i=\$((i + 1)); done
  echo "FAIL: the real failure"
fi
exit "\${FAKE_CHECK_STATUS:-0}"
FAKE
  chmod +x "$REPO/scripts/check.sh"
  g add -A
  g commit -q -m "chore: fake check" --no-verify
}

# Run stop-check.sh with the given hook JSON on stdin, from inside $REPO.
# Extra environment assignments may be passed as arguments after the JSON.
stop_run() { # $1 = stdin JSON, rest = VAR=value pairs
  local json=$1
  shift
  run --separate-stderr env -C "$REPO" -u CHECK_ON_STOP "$@" sh "$REPO/scripts/stop-check.sh" <<< "$json"
}

dirty_tree() {
  printf 'change\n' > "$REPO/untracked.txt"
}

@test "given the opt-in set and a dirty tree, when the check passes, then stop-check runs check.sh and exits 0" {
  install_fake_check
  dirty_tree
  stop_run '{"session_id":"s1","stop_hook_active":false}' CHECK_ON_STOP=1
  [ "$status" -eq 0 ]
  [ "$(grep -c 'check.sh ran' "$LOG")" -eq 1 ]
}

@test "given CHECK_ON_STOP unset, when stop-check runs on a dirty tree, then it exits 0 without running the check" {
  install_fake_check
  dirty_tree
  stop_run '{"stop_hook_active":false}' CHECK_ON_STOP=1 FAKE_CHECK_STATUS=0
  [ "$status" -eq 0 ]
  [ "$(grep -c 'check.sh ran' "$LOG")" -eq 1 ]
  : > "$LOG"
  stop_run '{"stop_hook_active":false}' FAKE_CHECK_STATUS=1
  [ "$status" -eq 0 ]
  [ ! -s "$LOG" ]
}

@test "given CHECK_ON_STOP is not 1, when stop-check runs on a dirty tree, then it exits 0 without running the check" {
  install_fake_check
  dirty_tree
  stop_run '{"stop_hook_active":false}' CHECK_ON_STOP=1
  [ "$status" -eq 0 ]
  : > "$LOG"
  stop_run '{"stop_hook_active":false}' CHECK_ON_STOP=0 FAKE_CHECK_STATUS=1
  [ "$status" -eq 0 ]
  [ ! -s "$LOG" ]
}

@test "given stop_hook_active true, when stop-check runs, then it exits 0 without running the check" {
  install_fake_check
  dirty_tree
  stop_run '{"stop_hook_active":false}' CHECK_ON_STOP=1
  [ "$status" -eq 0 ]
  : > "$LOG"
  stop_run '{"session_id":"s1","stop_hook_active": true}' CHECK_ON_STOP=1 FAKE_CHECK_STATUS=1
  [ "$status" -eq 0 ]
  [ ! -s "$LOG" ]
  stop_run '{"stop_hook_active":true}' CHECK_ON_STOP=1 FAKE_CHECK_STATUS=1
  [ "$status" -eq 0 ]
  [ ! -s "$LOG" ]
}

@test "given a clean working tree, when stop-check runs, then it exits 0 without running the check" {
  install_fake_check
  dirty_tree
  stop_run '{"stop_hook_active":false}' CHECK_ON_STOP=1
  [ "$status" -eq 0 ]
  [ -s "$LOG" ]
  rm "$REPO/untracked.txt"
  : > "$LOG"
  stop_run '{"stop_hook_active":false}' CHECK_ON_STOP=1 FAKE_CHECK_STATUS=1
  [ "$status" -eq 0 ]
  [ ! -s "$LOG" ]
}

@test "given only a staged change, when stop-check runs, then it counts as dirty and runs the check" {
  install_fake_check
  printf 'x\n' >> "$REPO/AGENTS.md"
  g add AGENTS.md
  stop_run '{"stop_hook_active":false}' CHECK_ON_STOP=1
  [ "$status" -eq 0 ]
  [ "$(grep -c 'check.sh ran' "$LOG")" -eq 1 ]
}

@test "given only an unstaged edit to a tracked file, when stop-check runs, then it counts as dirty and runs the check" {
  install_fake_check
  printf 'x\n' >> "$REPO/AGENTS.md"
  stop_run '{"stop_hook_active":false}' CHECK_ON_STOP=1
  [ "$status" -eq 0 ]
  [ "$(grep -c 'check.sh ran' "$LOG")" -eq 1 ]
}

@test "given a failing check on a dirty tree, when stop-check runs, then it exits 2 and writes the end of the check output to stderr" {
  install_fake_check
  dirty_tree
  stop_run '{"stop_hook_active":false}' CHECK_ON_STOP=1 FAKE_CHECK_STATUS=1
  [ "$status" -eq 2 ]
  [[ "$stderr" == *"FAIL: the real failure"* ]]
  [[ "$stderr" == *"noise line 299"* ]]
}

@test "given a failing check with long output, when stop-check runs, then stderr holds only the end of it" {
  install_fake_check
  dirty_tree
  stop_run '{"stop_hook_active":false}' CHECK_ON_STOP=1 FAKE_CHECK_STATUS=1
  [ "$status" -eq 2 ]
  [[ "$stderr" == *"FAIL: the real failure"* ]]
  [[ "$stderr" != *"noise line 0"$'\n'* ]]
}

@test "given stop-check.sh, when reading it, then it does not depend on jq" {
  [ -f "$REAL_ROOT/scripts/stop-check.sh" ]
  run ! grep -Eq '(^|[^[:alnum:]_])jq([^[:alnum:]_]|$)' "$REAL_ROOT/scripts/stop-check.sh"
}
