#!/usr/bin/env bats
# Tests for scripts/check-commit-messages.sh (Conventional Commits check).

load test_helper

setup() {
  make_repo
  g tag base
}

# Check a single message file; the content is written verbatim.
check_file() {
  printf '%s' "$1" > "$BATS_TEST_TMPDIR/msg"
  run --separate-stderr sh "$REPO/scripts/check-commit-messages.sh" --file "$BATS_TEST_TMPDIR/msg"
}

check_range() {
  run --separate-stderr sh "$REPO/scripts/check-commit-messages.sh" "$@"
}

# The allowed types, extracted from the real AGENTS.md "Commits:" line.
agents_types() {
  grep -m1 '^- Commits:' "$REAL_ROOT/AGENTS.md" |
    sed 's/.*types //; s/\. Example.*//' |
    tr ',' '\n' | tr -d '` ' | sed '/^$/d'
}

# --- --file mode: accepted subjects -----------------------------------------

@test "given each allowed type, when checking a message file, then it is accepted" {
  for t in feat fix docs chore refactor test style ci; do
    check_file "$t: do the thing
"
    [ "$status" -eq 0 ] || { echo "type $t rejected: $stderr" >&2; return 1; }
  done
}

@test "given a scope, a breaking marker, or both, when checking, then each is accepted" {
  for s in "feat(api): add x" "fix!: drop y" "feat(api)!: drop z" "ci(release-1.2/x_y): ok" "docs(a.b): ok"; do
    check_file "$s
"
    [ "$status" -eq 0 ] || { echo "rejected: $s ($stderr)" >&2; return 1; }
  done
}

@test "given a valid subject without trailing newline, when checking, then it is accepted" {
  check_file "feat: no newline"
  [ "$status" -eq 0 ]
}

@test "given fixup, squash, amend, Merge and Revert subjects, when checking, then they are accepted" {
  for s in "fixup! feat: x" "squash! feat: x" "amend! feat: x" "Merge branch 'a' into b" "Merge pull request #1 from a/b" 'Revert "feat: x"' 'Reapply "feat: x"'; do
    check_file "$s
"
    [ "$status" -eq 0 ] || { echo "rejected: $s ($stderr)" >&2; return 1; }
  done
}

@test "given a valid body after a valid subject, when checking, then only the subject matters" {
  check_file "feat: subject

this body line is not conventional at all
"
  [ "$status" -eq 0 ]
}

# --- --file mode: rejected subjects -----------------------------------------

@test "given invalid subjects, when checking a message file, then each is rejected with exit 1" {
  for s in "Feat: upper type" "FIX: upper" "feet: unknown type" "feature: unknown" "no colon here" "feat:nospace" "feat(api):nospace" "feat: " "feat:" "feat(api): " "feat(API): upper scope" "feat(a b): space in scope" "feat(a;b): bad char" "feat(): empty scope" "feat !: space before bang" " feat: leading space" "hello world"; do
    check_file "$s
"
    [ "$status" -eq 1 ] || { echo "accepted but should fail: '$s'" >&2; return 1; }
  done
}

@test "given an empty message file, when checking, then it exits 0 and leaves the decision to git" {
  check_file ""
  [ "$status" -eq 0 ]
}

@test "given only blank lines, when checking a message file, then it exits 0" {
  check_file "

   
"
  [ "$status" -eq 0 ]
}

@test "given a leading blank line then a valid subject, when checking, then it is accepted" {
  check_file "
feat: x
"
  [ "$status" -eq 0 ]
}

@test "given a leading blank line then a bad subject, when checking, then it is rejected" {
  check_file "
   
bad subject
"
  [ "$status" -eq 1 ]
}

@test "given a rejected message, when checking, then stderr shows the expected format and every allowed type" {
  check_file "bad message
"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"<type>(<scope>): <description>"* ]]
  for t in feat fix docs chore refactor test style ci; do
    [[ "$stderr" == *"$t"* ]]
  done
}

@test "given a message with leading comment lines, when checking, then comments are ignored and the first non-comment line is used" {
  check_file "# Please enter the commit message
# Lines starting with # are ignored
feat: real subject
"
  [ "$status" -eq 0 ]
  check_file "# comment
bad real subject
# another comment
feat: valid but not first
"
  [ "$status" -eq 1 ]
}

@test "given a message of only comments, when checking, then it exits 0 and leaves the decision to git" {
  check_file "# only a comment
# another
"
  [ "$status" -eq 0 ]
}

@test "given a conventional-looking comment line, when checking, then it does not count as the subject" {
  check_file "# feat: in a comment
not conventional
"
  [ "$status" -eq 1 ]
}

# --- range mode ---------------------------------------------------------------

@test "given a range of conventional commits, when checking, then it exits 0 silently" {
  empty_commit "feat(x): add thing"
  empty_commit "fix!: repair thing"
  empty_commit "fixup! feat(x): add thing"
  check_range base..HEAD
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -z "$stderr" ]
}

@test "given a Reapply commit in a range, when checking, then it is accepted" {
  empty_commit 'Reapply "feat: x"'
  check_range base..HEAD
  [ "$status" -eq 0 ]
}

@test "given an empty range, when checking, then it exits 0" {
  check_range base..HEAD
  [ "$status" -eq 0 ]
}

@test "given good and bad commits, when checking a range, then only the bad ones are listed as short sha and subject and it exits 1" {
  empty_commit "feat: good one"
  empty_commit "Add stuff"
  bad1=$(g rev-parse --short HEAD)
  empty_commit "fix(api): also good"
  empty_commit "Feat: wrong case"
  bad2=$(g rev-parse --short HEAD)
  check_range base..HEAD
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [[ "$stderr" == *"$bad1 Add stuff"* ]]
  [[ "$stderr" == *"$bad2 Feat: wrong case"* ]]
  [[ "$stderr" != *"good one"* ]]
  [[ "$stderr" != *"also good"* ]]
  [[ "$stderr" == *"<type>(<scope>): <description>"* ]]
}

@test "given a bad revision range, when checking, then it fails instead of passing" {
  check_range base..HEAD
  [ "$status" -eq 0 ]
  check_range nonexistent-ref..HEAD
  [ "$status" -ne 0 ]
  [[ "$stderr" != *"No such file"* ]]
}

@test "given a subject with a bad body line, when checking a range, then only the subject is judged" {
  g commit -q --allow-empty -m "feat: ok subject" -m "body without convention"
  check_range base..HEAD
  [ "$status" -eq 0 ]
}

# --- consistency with AGENTS.md ----------------------------------------------

@test "given AGENTS.md and the script, when comparing type lists, then they are identical" {
  expected=$(agents_types | sort | tr '\n' ' ')
  [ -n "$expected" ]
  [ "$(agents_types | wc -l)" -ge 8 ]
  # every AGENTS.md type is accepted by the script ...
  for t in $(agents_types); do
    check_file "$t: x
"
    [ "$status" -eq 0 ] || { echo "AGENTS.md type $t not accepted" >&2; return 1; }
  done
  # ... and the script's failure message lists exactly those types
  check_file "zzz: x
"
  [ "$status" -eq 1 ]
  for t in $(agents_types); do
    [[ "$stderr" == *"$t"* ]]
  done
  # the script source mentions no type that AGENTS.md lacks
  script_types=$(grep -Eo '\(feat\|[a-z|]+\)' "$REAL_ROOT/scripts/check-commit-messages.sh" | head -1 | tr -d '()' | tr '|' '\n' | sort | tr '\n' ' ')
  [ "$script_types" = "$expected" ]
}
