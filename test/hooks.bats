#!/usr/bin/env bats
# Characterization tests for .githooks/pre-commit and .githooks/pre-push.

load test_helper

setup() {
  make_repo
  enable_hooks
}

@test "given staged sources and no generated files, when committing, then pre-commit generates and commits the outputs" {
  printf '# Project\n\nNew content.\n' > "$REPO/AGENTS.md"
  g add AGENTS.md
  run g commit -m "docs: update context"
  [ "$status" -eq 0 ]
  files=$(g show --name-only --format= HEAD)
  [[ "$files" == *"AGENTS.md"* ]]
  [[ "$files" != *"CLAUDE.md"* ]]
  [[ "$files" != *"GEMINI.md"* ]]
  [[ "$files" != *".gemini"* ]]
  [[ "$files" == *".agents/agents/alpha.md"* ]]
  [[ "$files" == *".github/agents/alpha.agent.md"* ]]
  [[ "$files" == *".codex/agents/alpha.toml"* ]]
  [ -z "$(g status --porcelain)" ]
}

@test "given a staged agent edit, when committing, then the converted agents land in the same commit" {
  sed 's/^description: .*/description: Edited./' "$REPO/.claude/agents/beta.md" > "$BATS_TEST_TMPDIR/beta.new"
  mv "$BATS_TEST_TMPDIR/beta.new" "$REPO/.claude/agents/beta.md"
  g add .claude/agents/beta.md
  g commit -q -m "feat(agents): edit beta"
  g show HEAD:.agents/agents/beta.md | grep -q '^description: Edited\.'
  g show HEAD:.codex/agents/beta.toml | grep -q '^description = "Edited\."'
  g show HEAD:.github/agents/beta.agent.md | grep -q '^description: Edited\.'
}

@test "given a staged new skill source, when committing, then the generated Claude skill lands in the same commit" {
  mkdir -p "$REPO/.agents/skills/foo"
  printf -- '---\nname: foo\ndescription: Foo skill.\n---\n\n# Foo\n' > "$REPO/.agents/skills/foo/SKILL.md"
  g add .agents/skills/foo/SKILL.md
  run g commit -m "feat(skills): add foo"
  [ "$status" -eq 0 ]
  files=$(g show --name-only --format= HEAD)
  [[ "$files" == *".agents/skills/foo/SKILL.md"* ]]
  [[ "$files" == *".claude/skills/foo/SKILL.md"* ]]
  g show HEAD:.claude/skills/foo/SKILL.md | grep -q '^<!-- Generated from .agents/skills/foo/SKILL.md by scripts/sync-agent-files.sh'
  [ -z "$(g status --porcelain)" ]
}

@test "given a staged new rule source, when committing, then the generated Antigravity rule lands in the same commit" {
  mkdir -p "$REPO/.claude/rules"
  printf -- '---\ndescription: Foo rule.\npaths:\n  - "a/**"\n---\n\n# Foo\n' > "$REPO/.claude/rules/foo.md"
  g add .claude/rules/foo.md
  run g commit -m "feat(rules): add foo"
  [ "$status" -eq 0 ]
  files=$(g show --name-only --format= HEAD)
  [[ "$files" == *".claude/rules/foo.md"* ]]
  [[ "$files" == *".agents/rules/foo.md"* ]]
  g show HEAD:.agents/rules/foo.md | grep -Fxq 'trigger: glob'
  g show HEAD:.agents/rules/foo.md | grep -q '^<!-- Generated from .claude/rules/foo.md by scripts/sync-agent-files.sh'
  [ -z "$(g status --porcelain)" ]
}

@test "given a hand-edited generated file staged, when committing, then the commit is rejected" {
  make_synced_repo_hooks
  echo "hand edit" >> "$REPO/.agents/agents/alpha.md"
  g add .agents/agents/alpha.md
  before=$(g rev-parse HEAD)
  run g commit -m "chore: sneaky"
  [ "$status" -ne 0 ]
  [[ "$output" == *".agents/agents/alpha.md is generated from .claude/agents/alpha.md and was edited by hand."* ]]
  [ "$(g rev-parse HEAD)" = "$before" ]
}

# --- pre-push ---------------------------------------------------------------

make_remote() {
  git init -q --bare -b main "$BATS_TEST_TMPDIR/remote.git"
  g remote add origin "$BATS_TEST_TMPDIR/remote.git"
}

@test "given only clean commits, when pushing a new branch, then pre-push allows it" {
  make_remote
  run g push -q --no-verify -u origin main
  [ "$status" -eq 0 ]
  g checkout -q -b feat/x
  empty_commit "feat: x"
  run g push origin feat/x
  [ "$status" -eq 0 ]
  [ "$(git -C "$BATS_TEST_TMPDIR/remote.git" rev-parse feat/x)" = "$(g rev-parse HEAD)" ]
}

@test "given a fixup commit on a new branch, when pushing, then pre-push blocks and the remote has no such branch" {
  make_remote
  g push -q --no-verify origin main
  g checkout -q -b feat/x
  empty_commit "feat: x"
  empty_commit "fixup! feat: x"
  run g push origin feat/x
  [ "$status" -ne 0 ]
  [[ "$output" == *"Unsquashed fixup commits:"* ]]
  [[ "$output" == *"fixup! feat: x"* ]]
  run ! git -C "$BATS_TEST_TMPDIR/remote.git" rev-parse --verify -q feat/x
}

@test "given an existing remote branch, when pushing a new fixup commit on it, then only the new range is checked and it is blocked" {
  make_remote
  g checkout -q -b feat/x
  empty_commit "feat: x"
  g push -q origin feat/x
  empty_commit "squash! feat: x"
  run g push origin feat/x
  [ "$status" -ne 0 ]
  [[ "$output" == *"squash! feat: x"* ]]
}

@test "given an existing remote branch, when pushing clean commits on it, then the push succeeds" {
  make_remote
  g checkout -q -b feat/x
  empty_commit "feat: x"
  g push -q origin feat/x
  empty_commit "feat: y"
  run g push origin feat/x
  [ "$status" -eq 0 ]
}

@test "given a fixup commit already on another remote branch, when pushing a new branch containing it, then it is not blocked" {
  make_remote
  g checkout -q -b feat/old
  empty_commit "fixup! legacy"
  g push -q --no-verify origin feat/old
  g checkout -q -b feat/new
  empty_commit "feat: new"
  run g push origin feat/new
  [ "$status" -eq 0 ]
}

@test "given a branch deletion, when pushing, then pre-push does not block it" {
  make_remote
  g checkout -q -b feat/x
  empty_commit "fixup! whatever"
  g push -q --no-verify origin feat/x
  run g push origin --delete feat/x
  [ "$status" -eq 0 ]
}

@test "given an amend commit on a new branch, when pushing, then pre-push blocks it" {
  make_remote
  g push -q --no-verify origin main
  g checkout -q -b feat/x
  empty_commit "amend! feat: x"
  run g push origin feat/x
  [ "$status" -ne 0 ]
  [[ "$output" == *"amend! feat: x"* ]]
}

@test "given a remote sha unknown locally, when force-pushing a fixup commit, then pre-push falls back to the remotes check and blocks" {
  make_remote
  g push -q --no-verify origin main
  g checkout -q -b feat/x
  empty_commit "feat: x"
  g push -q origin feat/x
  # another clone advances the remote branch with a commit this repo never fetched
  other="$BATS_TEST_TMPDIR/other"
  git clone -q "$BATS_TEST_TMPDIR/remote.git" "$other"
  git -C "$other" config user.name Other
  git -C "$other" config user.email other@example.com
  git -C "$other" checkout -q feat/x
  git -C "$other" commit -q --allow-empty -m "feat: remote only"
  git -C "$other" push -q origin feat/x
  unknown=$(git -C "$other" rev-parse HEAD)
  run g cat-file -e "$unknown"
  [ "$status" -ne 0 ]
  empty_commit "fixup! feat: x"
  run g push --force origin feat/x
  [ "$status" -ne 0 ]
  [[ "$output" == *"fixup! feat: x"* ]]
  [ "$(git -C "$BATS_TEST_TMPDIR/remote.git" rev-parse feat/x)" = "$unknown" ]
}

@test "given a commit on main, when pushing main, then pre-push refuses it and the remote gets no main" {
  make_remote
  empty_commit "feat: on main"
  run g push origin main
  [ "$status" -ne 0 ]
  [[ "$output" == *"feature branch"* ]]
  [[ "$output" == *"PR"* ]]
  run ! git -C "$BATS_TEST_TMPDIR/remote.git" rev-parse --verify -q main
}

@test "given a feature branch, when pushing it to refs/heads/main, then pre-push refuses it" {
  make_remote
  g checkout -q -b feat/x
  empty_commit "feat: x"
  run g push origin feat/x:refs/heads/main
  [ "$status" -ne 0 ]
  [[ "$output" == *"feature branch"* ]]
  run ! git -C "$BATS_TEST_TMPDIR/remote.git" rev-parse --verify -q main
}

@test "given main on the remote, when deleting it, then pre-push refuses it and main is still there" {
  make_remote
  g push -q --no-verify origin main
  run g push origin --delete main
  [ "$status" -ne 0 ]
  [[ "$output" == *"feature branch"* ]]
  [[ "$output" == *"PR"* ]]
  [ "$(git -C "$BATS_TEST_TMPDIR/remote.git" rev-parse main)" = "$(g rev-parse main)" ]
}

@test "given a branch whose name only contains main, when pushing it, then pre-push allows it" {
  make_remote
  g checkout -q -b feat/main-page
  empty_commit "feat: main page"
  run g push origin feat/main-page
  [ "$status" -eq 0 ]
  g checkout -q -b feat/main
  empty_commit "feat: main"
  run g push origin feat/main
  [ "$status" -eq 0 ]
}

@test "given a fixup commit, when pushing a feature branch, then the fixup check still blocks it after the main check" {
  make_remote
  g checkout -q -b feat/x
  empty_commit "fixup! whatever"
  run g push origin feat/x
  [ "$status" -ne 0 ]
  [[ "$output" == *"fixup! whatever"* ]]
  [[ "$output" != *"feature branch"* ]]
}

# --- commit-msg ---------------------------------------------------------------

@test "given hooks enabled, when committing with a non-conventional message, then commit-msg blocks it" {
  printf 'x\n' > "$REPO/file.txt"
  g add file.txt
  before=$(g rev-parse HEAD)
  run g commit -m "added some stuff"
  [ "$status" -ne 0 ]
  [[ "$output" == *"<type>(<scope>): <description>"* ]]
  [ "$(g rev-parse HEAD)" = "$before" ]
}

@test "given hooks enabled, when committing with a conventional message, then commit-msg allows it" {
  printf 'x\n' > "$REPO/file.txt"
  g add file.txt
  run g commit -m "feat(files): add file"
  [ "$status" -eq 0 ]
  [ "$(g log -1 --format=%s)" = "feat(files): add file" ]
}

@test "given hooks enabled, when committing with a fixup commit, then commit-msg allows it" {
  printf 'x\n' > "$REPO/file.txt"
  g add file.txt
  run g commit -m "fixup! chore: initial sources"
  [ "$status" -eq 0 ]
}

@test "given hooks enabled, when committing with an empty message allowed, then commit-msg does not block it" {
  printf 'x\n' > "$REPO/file.txt"
  g add file.txt
  run g commit --allow-empty-message -m ''
  [ "$status" -eq 0 ]
}
