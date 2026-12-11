#!/usr/bin/env bats
# Characterization tests for scripts/install-hooks.sh.

load test_helper

setup() {
  make_repo
}

install() {
  run --separate-stderr sh "$REPO/scripts/install-hooks.sh"
}

@test "given a directory that is not a git repository, when installing, then it exits 0 and prints nothing" {
  isolate_git
  plain="$BATS_TEST_TMPDIR/plain"
  mkdir -p "$plain/scripts"
  cp "$REAL_ROOT/scripts/install-hooks.sh" "$plain/scripts/"
  # keep git from discovering any enclosing repository
  export GIT_CEILING_DIRECTORIES="$BATS_TEST_TMPDIR"
  run --separate-stderr sh "$plain/scripts/install-hooks.sh"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -z "$stderr" ]
}

@test "given a repo with no hooks configured, when installing, then core.hooksPath is set to .githooks and stdout stays empty" {
  install
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [[ "$stderr" == "Enabled git hooks in .githooks" ]]
  [ "$(g config --get core.hooksPath)" = ".githooks" ]
}

@test "given only sample hooks in .git/hooks, when installing, then the samples are ignored and hooks are enabled" {
  mkdir -p "$REPO/.git/hooks"
  printf '#!/bin/sh\n' > "$REPO/.git/hooks/pre-commit.sample"
  install
  [ "$status" -eq 0 ]
  [ "$(g config --get core.hooksPath)" = ".githooks" ]
}

@test "given hooksPath already .githooks, when installing, then it is a silent no-op" {
  g config core.hooksPath .githooks
  install
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -z "$stderr" ]
  [ "$(g config --get core.hooksPath)" = ".githooks" ]
}

@test "given a different core.hooksPath, when installing, then it is left alone and a message names the existing path" {
  g config core.hooksPath other-hooks
  install
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [[ "$stderr" == *"core.hooksPath is already 'other-hooks'."* ]]
  [[ "$stderr" == *"To keep agent files in sync, block fixup pushes and enforce Conventional Commits"* ]]
  [[ "$stderr" == *".githooks/pre-commit"* ]]
  [[ "$stderr" == *".githooks/pre-push"* ]]
  [[ "$stderr" == *".githooks/commit-msg"* ]]
  [ "$(g config --get core.hooksPath)" = "other-hooks" ]
}

@test "given a custom hook in .git/hooks, when installing, then hooksPath is not set and a message explains" {
  mkdir -p "$REPO/.git/hooks"
  printf '#!/bin/sh\nexit 0\n' > "$REPO/.git/hooks/pre-commit"
  install
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [[ "$stderr" == *"Custom hooks found in "*"/.git/hooks."* ]]
  [[ "$stderr" == *"To keep agent files in sync, block fixup pushes and enforce Conventional Commits"* ]]
  [[ "$stderr" == *".githooks/commit-msg"* ]]
  [ -z "$(g config --get core.hooksPath || true)" ]
  [ -f "$REPO/.git/hooks/pre-commit" ]
}

@test "given a hooks directory containing only a subdirectory, when installing, then it is not counted as a custom hook" {
  mkdir -p "$REPO/.git/hooks/subdir"
  install
  [ "$status" -eq 0 ]
  [ "$(g config --get core.hooksPath)" = ".githooks" ]
}

@test "given installation ran once, when installing again, then the second run is silent" {
  install
  install
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -z "$stderr" ]
}
