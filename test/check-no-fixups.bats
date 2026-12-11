#!/usr/bin/env bats
# Characterization tests for scripts/check-no-fixups.sh.

load test_helper

setup() {
  make_repo
  g tag base
}

check() {
  run --separate-stderr sh "$REPO/scripts/check-no-fixups.sh" "$@"
}

@test "given a range of ordinary commits, when checking, then it exits 0 silently" {
  empty_commit "feat(x): add thing"
  empty_commit "fix(x): repair thing"
  check base..HEAD
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -z "$stderr" ]
}

@test "given an empty range, when checking, then it exits 0" {
  check base..HEAD
  [ "$status" -eq 0 ]
}

@test "given fixup, squash and amend commits, when checking, then it exits 1 and lists each with the hint" {
  empty_commit "feat(x): add thing"
  empty_commit "fixup! feat(x): add thing"
  empty_commit "squash! feat(x): add thing"
  empty_commit "amend! feat(x): add thing"
  check base..HEAD
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [[ "$stderr" == "Unsquashed fixup commits:"* ]]
  [[ "$stderr" =~ \ \ [0-9a-f]+\ fixup!\ feat ]]
  [[ "$stderr" =~ \ \ [0-9a-f]+\ squash!\ feat ]]
  [[ "$stderr" =~ \ \ [0-9a-f]+\ amend!\ feat ]]
  [[ "$stderr" == *"GIT_SEQUENCE_EDITOR=: git rebase -i --autosquash origin/main"* ]]
}

@test "given a fixup commit outside the range, when checking, then it is not reported" {
  empty_commit "fixup! old"
  g tag mid
  empty_commit "feat: new"
  check mid..HEAD
  [ "$status" -eq 0 ]
}

@test "given a subject that only mentions fixup! mid-line, when checking, then it passes" {
  empty_commit "docs: explain the fixup! prefix"
  empty_commit "fixup!no-space"
  check base..HEAD
  [ "$status" -eq 0 ]
}

@test "given git rev-list arguments like --not, when checking, then they are passed through to git log" {
  empty_commit "fixup! something"
  g tag tip
  check tip --not base
  [ "$status" -eq 1 ]
  check tip --not tip
  [ "$status" -eq 0 ]
}

@test "given a bad revision range, when checking, then git's failure fails the check (exit non-zero, nothing reported as fixups)" {
  check no-such-ref..HEAD
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"no-such-ref"* ]]
  [[ "$stderr" != *"Unsquashed fixup commits"* ]]
}
