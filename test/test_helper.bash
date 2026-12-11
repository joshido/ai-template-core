# Shared helpers for the bats suites. Every test works in an isolated temp git
# repo that holds copies of the real scripts and hooks; the real repo is never
# modified.

bats_require_minimum_version 1.5.0

REAL_ROOT=$(cd "$BATS_TEST_DIRNAME/.." && pwd)

# Keep git independent of the developer's own configuration.
isolate_git() {
  export GIT_CONFIG_GLOBAL=/dev/null
  export GIT_CONFIG_SYSTEM=/dev/null
  export GIT_CONFIG_NOSYSTEM=1
  export GIT_TERMINAL_PROMPT=0
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
}

# Create $REPO: an initialised repo with the scripts, hooks and fixture
# sources committed, but no generated files yet.
make_repo() {
  isolate_git
  REPO="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$REPO"
  git -C "$REPO" init -q -b main
  git -C "$REPO" config user.name "Test User"
  git -C "$REPO" config user.email "test@example.com"
  git -C "$REPO" config commit.gpgsign false

  mkdir -p "$REPO/scripts" "$REPO/.githooks" "$REPO/.claude/agents"
  cp -p "$REAL_ROOT"/scripts/*.sh "$REPO/scripts/"
  cp -p "$REAL_ROOT"/.githooks/* "$REPO/.githooks/"

  printf '# Project\n\nShared context.\n' > "$REPO/AGENTS.md"

  cat > "$REPO/.claude/agents/alpha.md" <<'AGENT'
---
name: alpha
description: First fixture agent.
model: sonnet
antigravity-model: pro
copilot-model: GPT Test (copilot)
tools: Bash, Read, Write, Edit, Glob, Grep
---

# Alpha

Alpha body line.
AGENT

  cat > "$REPO/.claude/agents/beta.md" <<'AGENT'
---
name: beta
description: Second fixture agent without tools or tool-specific models.
model: haiku
---

# Beta

Beta body line.
AGENT

  git -C "$REPO" add -A
  git -C "$REPO" commit -q -m "chore: initial sources"
}

# Run the sync script inside $REPO, keeping stdout and stderr apart.
sync_run() {
  run --separate-stderr sh "$REPO/scripts/sync-agent-files.sh" "$@"
}

# Run a git command in $REPO.
g() {
  git -C "$REPO" "$@"
}

# Make an empty commit with the given subject.
empty_commit() {
  g commit -q --allow-empty -m "$1"
}

# Turn on the repo's own hooks.
enable_hooks() {
  g config core.hooksPath .githooks
}

# Commit generated files for the current sources, bypassing hooks.
make_synced_repo_hooks() {
  sh "$REPO/scripts/sync-agent-files.sh" --staged > /dev/null
  g commit -q -m "chore: generated" --no-verify
}
