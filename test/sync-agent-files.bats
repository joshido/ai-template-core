#!/usr/bin/env bats
# Characterization tests for scripts/sync-agent-files.sh.

load test_helper

setup() {
  make_repo
}

# Change the description of a fixture agent source.
edit_desc() { # $1 = agent name
  sed 's/^description: .*/description: Changed description./' "$REPO/.claude/agents/$1.md" > "$BATS_TEST_TMPDIR/edit.new"
  mv "$BATS_TEST_TMPDIR/edit.new" "$REPO/.claude/agents/$1.md"
}

FULL_TOOLS='tools:
  - run_command
  - read_file
  - write_file
  - edit_file
  - search_web'

# --- generation -------------------------------------------------------------

@test "given sources only, when syncing, then all generated files are written and reported" {
  sync_run
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/CLAUDE.md" ]
  [ ! -e "$REPO/GEMINI.md" ]
  [ ! -e "$REPO/.gemini" ]
  [ -f "$REPO/.agents/agents/alpha.md" ]
  [ -f "$REPO/.agents/agents/beta.md" ]
  [ -f "$REPO/.github/agents/alpha.agent.md" ]
  [ -f "$REPO/.github/agents/beta.agent.md" ]
  [[ "$output" == *"Updated .agents/agents/alpha.md"* ]]
  [[ "$output" != *"CLAUDE.md"* ]]
  [[ "$output" != *"GEMINI.md"* ]]
  [[ "$output" == *"Updated .github/agents/beta.agent.md"* ]]
}

@test "given AGENTS.md, when syncing, then no top-level context copy is generated" {
  sync_run
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/GEMINI.md" ]
  [ ! -e "$REPO/CLAUDE.md" ]
}

@test "given a second run, when nothing changed, then it prints nothing and exits 0" {
  sync_run
  sync_run
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -z "$stderr" ]
}

@test "given an out-of-date output that was not hand edited, when syncing, then it is rewritten" {
  sync_run
  g add -A && g commit -q -m "gen"
  edit_desc alpha
  sync_run
  [ "$status" -eq 0 ]
  [[ "$output" == *"Updated .agents/agents/alpha.md"* ]]
  [[ "$output" == *"Updated .github/agents/alpha.agent.md"* ]]
  grep -q 'Changed description\.' "$REPO/.agents/agents/alpha.md"
}

# --- frontmatter conversion -------------------------------------------------

@test "given an agent with all fields, when converting to Antigravity, then name, description, antigravity model and mapped tools remain" {
  sync_run
  run cat "$REPO/.agents/agents/alpha.md"
  expected='---
name: alpha
description: First fixture agent.
model: pro
tools:
  - run_command
  - read_file
  - write_file
  - edit_file
---

<!-- Generated from .claude/agents/alpha.md by scripts/sync-agent-files.sh. Edit that file instead. -->

# Alpha

Alpha body line.'
  [ "$output" = "$expected" ]
}

@test "given an agent with all fields, when converting to Copilot, then the copilot model is used and tools are a deduplicated quoted list" {
  sync_run
  run cat "$REPO/.github/agents/alpha.agent.md"
  expected='---
name: alpha
description: First fixture agent.
model: GPT Test (copilot)
tools: ["execute", "read", "edit", "search"]
---

<!-- Generated from .claude/agents/alpha.md by scripts/sync-agent-files.sh. Edit that file instead. -->

# Alpha

Alpha body line.'
  [ "$output" = "$expected" ]
}

@test "given the Claude model field, when converting, then it is dropped from both outputs" {
  sync_run
  run ! grep -q 'sonnet' "$REPO/.agents/agents/alpha.md"
  run ! grep -q 'sonnet' "$REPO/.github/agents/alpha.agent.md"
  run ! grep -q '^model: haiku' "$REPO/.agents/agents/beta.md"
  run ! grep -q '^model: haiku' "$REPO/.github/agents/beta.agent.md"
}

@test "given an agent without tools or tool-specific models, when converting, then Antigravity gets no model line and the full explicit tool list" {
  sync_run
  run cat "$REPO/.agents/agents/beta.md"
  expected='---
name: beta
description: Second fixture agent without tools or tool-specific models.
tools:
  - run_command
  - read_file
  - write_file
  - edit_file
  - search_web
---

<!-- Generated from .claude/agents/beta.md by scripts/sync-agent-files.sh. Edit that file instead. -->

# Beta

Beta body line.'
  [ "$output" = "$expected" ]
  run ! grep -q '^tools:' "$REPO/.github/agents/beta.agent.md"
  run ! grep -q '^model:' "$REPO/.github/agents/beta.agent.md"
}

@test "given an agent with a model but no tools line, when converting, then both the model and the full tool list are emitted" {
  printf -- '---\nname: full\ndescription: Full.\nantigravity-model: inherit\n---\n\nBody.\n' > "$REPO/.claude/agents/full.md"
  sync_run
  [ "$status" -eq 0 ]
  grep -qx 'model: inherit' "$REPO/.agents/agents/full.md"
  [ "$(sed -n '/^tools:/,/^---$/p' "$REPO/.agents/agents/full.md" | sed '$d')" = "$FULL_TOOLS" ]
}

@test "given each valid antigravity-model value, when converting, then it is copied as is" {
  for m in inherit flash pro; do
    printf -- '---\nname: m-%s\ndescription: M.\nantigravity-model: %s\n---\n\nBody.\n' "$m" "$m" > "$REPO/.claude/agents/m-$m.md"
  done
  sync_run
  [ "$status" -eq 0 ]
  for m in inherit flash pro; do
    grep -qx "model: $m" "$REPO/.agents/agents/m-$m.md"
  done
}

@test "given a Gemini-style gemini-model line, when converting, then it is ignored" {
  printf -- '---\nname: old\ndescription: Old.\ngemini-model: pro\n---\n\nBody.\n' > "$REPO/.claude/agents/old.md"
  sync_run
  [ "$status" -eq 0 ]
  run ! grep -q 'model' "$REPO/.agents/agents/old.md"
}

@test "given an invalid antigravity-model, when syncing, then it fails naming the source and writes nothing" {
  printf -- '---\nname: bad\ndescription: Bad.\nantigravity-model: turbo\n---\n\nBody.\n' > "$REPO/.claude/agents/bad.md"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/bad.md: antigravity-model must be inherit, flash or pro"* ]]
  [ -z "$output" ]
  [ ! -e "$REPO/.agents" ]
  [ ! -e "$REPO/.github" ]
}

@test "given an invalid antigravity-model, when running --check, then it fails with the same message" {
  printf -- '---\nname: bad\ndescription: Bad.\nantigravity-model: gemini-3-pro\n---\n\nBody.\n' > "$REPO/.claude/agents/bad.md"
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/bad.md: antigravity-model must be inherit, flash or pro"* ]]
  [ ! -e "$REPO/.agents" ]
}

@test "given an invalid antigravity-model on one agent and a stale output on another, when syncing, then nothing is rewritten" {
  sync_run
  g add -A && g commit -q -m gen
  edit_desc alpha
  printf -- '---\nname: bad\ndescription: Bad.\nantigravity-model: Pro\n---\n\nBody.\n' > "$REPO/.claude/agents/bad.md"
  sync_run
  [ "$status" -eq 1 ]
  [ -z "$(g status --porcelain -- .agents .github)" ]
}

@test "given WebSearch and WebFetch tools, when converting, then Antigravity maps only search, warns for fetch, and Copilot dedupes to one web" {
  cat > "$REPO/.claude/agents/web.md" <<'AGENT'
---
name: web
description: Web agent.
tools: WebSearch, WebFetch
---

Body.
AGENT
  sync_run
  [ "$status" -eq 0 ]
  grep -qx '  - search_web' "$REPO/.agents/agents/web.md"
  [[ "$stderr" == *".claude/agents/web.md: no antigravity equivalent for tool WebFetch, skipped"* ]]
  run ! grep -q 'web_fetch\|WebFetch' "$REPO/.agents/agents/web.md"
  grep -qx 'tools: \["web"\]' "$REPO/.github/agents/web.agent.md"
}

@test "given Glob and Grep tools, when converting, then Antigravity warns and skips each while Copilot maps them" {
  cat > "$REPO/.claude/agents/find.md" <<'AGENT'
---
name: find
description: Finder.
tools: Read, Glob, Grep
---

Body.
AGENT
  sync_run
  [ "$status" -eq 0 ]
  [[ "$stderr" == *".claude/agents/find.md: no antigravity equivalent for tool Glob, skipped"* ]]
  [[ "$stderr" == *".claude/agents/find.md: no antigravity equivalent for tool Grep, skipped"* ]]
  [[ "$stderr" != *"copilot equivalent"* ]]
  run ! grep -q 'glob\|grep' "$REPO/.agents/agents/find.md"
  grep -qx '  - read_file' "$REPO/.agents/agents/find.md"
  grep -qx 'tools: \["read", "search"\]' "$REPO/.github/agents/find.agent.md"
}

@test "given Antigravity tool names, when mapping duplicates like Write and Edit, then each appears once in the list" {
  printf -- '---\nname: dup\ndescription: Dup.\ntools: Read, Read, Bash, Bash\n---\n\nBody.\n' > "$REPO/.claude/agents/dup.md"
  sync_run
  [ "$(grep -c '^  - read_file' "$REPO/.agents/agents/dup.md")" -eq 1 ]
  [ "$(grep -c '^  - run_command' "$REPO/.agents/agents/dup.md")" -eq 1 ]
}

@test "given an unknown tool, when converting, then a warning per target goes to stderr and the tool is skipped" {
  cat > "$REPO/.claude/agents/odd.md" <<'AGENT'
---
name: odd
description: Odd agent.
tools: Read, Teleport
---

Body.
AGENT
  sync_run
  [ "$status" -eq 0 ]
  [[ "$stderr" == *".claude/agents/odd.md: no antigravity equivalent for tool Teleport, skipped"* ]]
  [[ "$stderr" == *".claude/agents/odd.md: no copilot equivalent for tool Teleport, skipped"* ]]
  [[ "$output" != *"Teleport"* ]]
  run ! grep -q Teleport "$REPO/.agents/agents/odd.md"
  grep -qx '  - read_file' "$REPO/.agents/agents/odd.md"
  grep -qx 'tools: \["read"\]' "$REPO/.github/agents/odd.agent.md"
}

NONE_MSG='.claude/agents/none.md: none of its tools map to Antigravity; add a mappable tool (Bash, Read, Write, Edit, WebSearch)'

unmappable_agent() {
  printf -- '---\nname: none\ndescription: None.\ntools: Teleport, Glob, Grep\n---\n\nBody.\n' > "$REPO/.claude/agents/none.md"
}

@test "given a tools line where no tool maps to Antigravity, when syncing, then it fails with the message and writes nothing" {
  unmappable_agent
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"$NONE_MSG"* ]]
  [ -z "$output" ]
  [ ! -e "$REPO/.agents" ]
  [ ! -e "$REPO/.github" ]
}

@test "given a tools line where no tool maps to Antigravity, when running --check, then it fails with the message" {
  unmappable_agent
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"$NONE_MSG"* ]]
  [ ! -e "$REPO/.agents" ]
}

@test "given a tools line where no tool maps to Antigravity, when syncing with --staged, then it fails and stages nothing" {
  unmappable_agent
  g add .claude/agents/none.md
  sync_run --staged
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"$NONE_MSG"* ]]
  [ ! -e "$REPO/.agents" ]
  [ -z "$(g diff --cached --name-only | grep -v '^.claude/')" ]
}

@test "given an unmappable agent and a stale output elsewhere, when syncing, then nothing is rewritten" {
  sync_run
  g add -A && g commit -q -m gen
  edit_desc alpha
  unmappable_agent
  sync_run
  [ "$status" -eq 1 ]
  [ -z "$(g status --porcelain -- .agents .github)" ]
}

@test "given a body containing a horizontal rule, when converting, then the body is preserved verbatim" {
  cat > "$REPO/.claude/agents/rule.md" <<'AGENT'
---
name: rule
description: Rule.
---

Before

---

After
AGENT
  sync_run
  tail -n 5 "$REPO/.agents/agents/rule.md" > "$BATS_TEST_TMPDIR/tail"
  [ "$(cat "$BATS_TEST_TMPDIR/tail")" = "$(printf 'Before\n\n---\n\nAfter')" ]
}

# --- --check ----------------------------------------------------------------

@test "given generated files in sync, when running --check, then it exits 0 silently and changes nothing" {
  sync_run
  before=$(find "$REPO" -path "$REPO/.git" -prune -o -type f -exec cksum {} + | sort)
  sync_run --check
  after=$(find "$REPO" -path "$REPO/.git" -prune -o -type f -exec cksum {} + | sort)
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -z "$stderr" ]
  [ "$before" = "$after" ]
}

@test "given missing generated files, when running --check, then it exits 1 naming each as out of date and writes nothing" {
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/agents/alpha.md is out of date. Run scripts/sync-agent-files.sh"* ]]
  [[ "$stderr" == *".github/agents/beta.agent.md is out of date."* ]]
  [[ "$stderr" != *"CLAUDE.md"* ]]
  [[ "$stderr" != *"GEMINI.md"* ]]
  [ ! -e "$REPO/.agents" ]
}

@test "given a stale generated file, when running --check, then it exits 1 with an out-of-date message" {
  sync_run
  edit_desc alpha
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/agents/alpha.md is out of date."* ]]
  [[ "$stderr" == *".github/agents/alpha.agent.md is out of date."* ]]
  [[ "$stderr" != *"beta"* ]]
  [[ "$stderr" != *"GEMINI.md"* ]]
}

@test "given a generated agent whose source was removed, when running --check, then it exits 1 saying it is stale and keeps the file" {
  sync_run
  rm "$REPO/.claude/agents/beta.md"
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/agents/beta.md is stale (its source was removed). Run scripts/sync-agent-files.sh"* ]]
  [[ "$stderr" == *".github/agents/beta.agent.md is stale"* ]]
  [ -e "$REPO/.agents/agents/beta.md" ]
}

@test "given a hand-edited generated file, when running --check, then it only reports out of date and does not refuse" {
  sync_run
  g add -A && g commit -q -m gen
  echo "hand edit" >> "$REPO/.agents/agents/alpha.md"
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/agents/alpha.md is out of date."* ]]
  [[ "$stderr" != *"edited by hand"* ]]
}

# --- hand edits -------------------------------------------------------------

@test "given an unstaged hand edit to a generated file, when syncing, then it refuses with exit 1, explains, and keeps the edit" {
  sync_run
  g add -A && g commit -q -m gen
  echo "hand edit" >> "$REPO/.agents/agents/alpha.md"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/agents/alpha.md is generated from .claude/agents/alpha.md and was edited by hand."* ]]
  [[ "$stderr" == *"Move the change to .claude/agents/alpha.md, then undo it here: git checkout HEAD -- .agents/agents/alpha.md"* ]]
  grep -q "hand edit" "$REPO/.agents/agents/alpha.md"
}

@test "given a refused hand edit, when another generated file is also stale, then nothing is rewritten" {
  sync_run
  g add -A && g commit -q -m gen
  echo "hand edit" >> "$REPO/.agents/agents/alpha.md"
  edit_desc beta
  sync_run
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  run ! grep -q 'Changed' "$REPO/.agents/agents/beta.md"
  run ! grep -q 'Changed' "$REPO/.github/agents/beta.agent.md"
}

@test "given a hand-edited generated agent, when syncing, then the message names its .claude/agents source" {
  sync_run
  g add -A && g commit -q -m gen
  echo "hand edit" >> "$REPO/.github/agents/alpha.agent.md"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".github/agents/alpha.agent.md is generated from .claude/agents/alpha.md and was edited by hand."* ]]
}

@test "given a staged hand edit to a generated file, when syncing with --staged, then it refuses with exit 1" {
  sync_run
  g add -A && g commit -q -m gen
  echo "hand edit" >> "$REPO/.agents/agents/alpha.md"
  g add .agents/agents/alpha.md
  sync_run --staged
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/agents/alpha.md is generated from .claude/agents/alpha.md and was edited by hand."* ]]
  grep -q "hand edit" "$REPO/.agents/agents/alpha.md"
}

@test "given a hand edit that already equals the new output, when syncing, then it is not treated as a hand edit" {
  sync_run
  g add -A && g commit -q -m gen
  cp "$REPO/.agents/agents/alpha.md" "$BATS_TEST_TMPDIR/alpha.old"
  edit_desc alpha
  sync_run
  cp "$REPO/.agents/agents/alpha.md" "$BATS_TEST_TMPDIR/alpha.new"
  g checkout -q -- .agents .github
  cp "$BATS_TEST_TMPDIR/alpha.new" "$REPO/.agents/agents/alpha.md"
  # working tree now already equals the new output while HEAD has the old one
  sync_run
  [ "$status" -eq 0 ]
  [[ "$output" != *".agents/agents/alpha.md"* ]]
  [[ "$output" == *"Updated .github/agents/alpha.agent.md"* ]]
}

# --- --staged ---------------------------------------------------------------

@test "given an unstaged source edit, when syncing with --staged, then the generated files come from the index and are staged" {
  sync_run
  g add -A && g commit -q -m gen
  sed 's/^description: .*/description: Staged change./' "$REPO/.claude/agents/alpha.md" > "$BATS_TEST_TMPDIR/a.new"
  mv "$BATS_TEST_TMPDIR/a.new" "$REPO/.claude/agents/alpha.md"
  g add .claude/agents/alpha.md
  sed 's/^description: .*/description: Unstaged change./' "$REPO/.claude/agents/alpha.md" > "$BATS_TEST_TMPDIR/a.new"
  mv "$BATS_TEST_TMPDIR/a.new" "$REPO/.claude/agents/alpha.md"
  sync_run --staged
  [ "$status" -eq 0 ]
  [[ "$output" == *"Updated .agents/agents/alpha.md"* ]]
  grep -q 'Staged change' "$REPO/.agents/agents/alpha.md"
  run ! grep -q 'Unstaged change' "$REPO/.agents/agents/alpha.md"
  g show :.agents/agents/alpha.md | grep -q 'Staged change'
  g show :.github/agents/alpha.agent.md | grep -q 'Staged change'
  # the unstaged source edit is untouched
  grep -q 'Unstaged change' "$REPO/.claude/agents/alpha.md"
}

@test "given a staged agent source change, when syncing with --staged, then both converted outputs are staged" {
  sync_run
  g add -A && g commit -q -m gen
  sed 's/^description: .*/description: Changed description./' "$REPO/.claude/agents/alpha.md" > "$BATS_TEST_TMPDIR/alpha.new"
  mv "$BATS_TEST_TMPDIR/alpha.new" "$REPO/.claude/agents/alpha.md"
  g add .claude/agents/alpha.md
  sync_run --staged
  [ "$status" -eq 0 ]
  g show :.agents/agents/alpha.md | grep -q '^description: Changed description\.'
  g show :.github/agents/alpha.agent.md | grep -q '^description: Changed description\.'
  [ -z "$(g diff --name-only)" ]
}

@test "given no generated files yet, when syncing with --staged, then the new files are written and added to the index" {
  sync_run --staged
  [ "$status" -eq 0 ]
  g ls-files --error-unmatch .agents/agents/alpha.md .github/agents/beta.agent.md
}

@test "given a working tree file already current but not staged, when syncing with --staged, then it is staged without an Updated message" {
  sync_run
  [ -z "$(g diff --cached --name-only)" ]
  sync_run --staged
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  g ls-files --error-unmatch .agents/agents/alpha.md
}

@test "given an agent source that is untracked, when syncing with --staged, then it is ignored" {
  g reset -q
  cat > "$REPO/.claude/agents/gamma.md" <<'AGENT'
---
name: gamma
description: Untracked.
---

Body.
AGENT
  sync_run --staged
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/.agents/agents/gamma.md" ]
}

# --- stale generated agents -------------------------------------------------

@test "given a generated agent whose source was deleted, when syncing, then both generated copies are removed" {
  sync_run
  g add -A && g commit -q -m gen
  rm "$REPO/.claude/agents/beta.md"
  sync_run
  [ "$status" -eq 0 ]
  [[ "$output" == *"Removed .agents/agents/beta.md"* ]]
  [[ "$output" == *"Removed .github/agents/beta.agent.md"* ]]
  [ ! -e "$REPO/.agents/agents/beta.md" ]
  [ ! -e "$REPO/.github/agents/beta.agent.md" ]
  [ -e "$REPO/.agents/agents/alpha.md" ]
}

@test "given a hand-written agent without the marker, when syncing, then it is left alone" {
  sync_run
  printf -- '---\nname: mine\ndescription: Hand written.\n---\n\nMine.\n' > "$REPO/.agents/agents/mine.md"
  printf -- '---\nname: mine\n---\n\nMine.\n' > "$REPO/.github/agents/mine.agent.md"
  sync_run
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -e "$REPO/.agents/agents/mine.md" ]
  [ -e "$REPO/.github/agents/mine.agent.md" ]
  sync_run --check
  [ "$status" -eq 0 ]
}

@test "given a stale agent removed with --staged, when syncing, then it is also removed from the index" {
  sync_run --staged
  g commit -q -m gen
  g rm -q .claude/agents/beta.md
  sync_run --staged
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/.agents/agents/beta.md" ]
  run g ls-files
  [[ "$output" != *beta* ]]
}

@test "given a stale generated agent with hand edits, when syncing, then it refuses and says its source was removed" {
  sync_run
  g add -A && g commit -q -m gen
  rm "$REPO/.claude/agents/beta.md"
  echo "hand edit" >> "$REPO/.agents/agents/beta.md"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/agents/beta.md was generated from .claude/agents/beta.md, which was removed, and has hand edits."* ]]
  [[ "$stderr" == *"Restore .claude/agents/beta.md, or discard the edits: git checkout HEAD -- .agents/agents/beta.md"* ]]
  [ -e "$REPO/.agents/agents/beta.md" ]
}

@test "given no .claude/agents directory content, when syncing, then nothing is generated" {
  g rm -q -r .claude/agents
  sync_run
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/GEMINI.md" ]
  [ ! -e "$REPO/CLAUDE.md" ]
  [ -z "$(ls -A "$REPO/.agents/agents" 2>/dev/null)" ]
}

# --- CLAUDE.md is hand-kept, never generated ---------------------------------

claude_fixture() {
  printf '<!-- hand kept -->\n@AGENTS.md\n\nodd content \001 without trailing newline' > "$REPO/CLAUDE.md"
  g add CLAUDE.md && g commit -q -m "chore: add CLAUDE.md"
  cp "$REPO/CLAUDE.md" "$BATS_TEST_TMPDIR/claude.orig"
}

@test "given a hand-kept CLAUDE.md, when syncing, then it is left byte-identical and not mentioned" {
  claude_fixture
  sync_run
  [ "$status" -eq 0 ]
  [[ "$output" != *"CLAUDE.md"* ]]
  cmp "$REPO/CLAUDE.md" "$BATS_TEST_TMPDIR/claude.orig"
  sync_run
  [ -z "$output" ]
}

@test "given a hand-kept CLAUDE.md, when syncing with --staged, then it is left byte-identical and not staged" {
  claude_fixture
  printf '# Project\n\nStaged change.\n' > "$REPO/AGENTS.md"
  g add AGENTS.md
  sync_run --staged
  [ "$status" -eq 0 ]
  cmp "$REPO/CLAUDE.md" "$BATS_TEST_TMPDIR/claude.orig"
  [[ "$(g diff --cached --name-only)" != *"CLAUDE.md"* ]]
}

@test "given a hand-kept CLAUDE.md and generated files in sync, when running --check, then it exits 0 and CLAUDE.md is untouched" {
  claude_fixture
  sync_run
  sync_run --check
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -z "$stderr" ]
  cmp "$REPO/CLAUDE.md" "$BATS_TEST_TMPDIR/claude.orig"
}

# --- Codex custom agents (.codex/agents/*.toml) ---------------------------

codex_fixture() {
  cat > "$REPO/.claude/agents/cdx.md" <<'AGENT'
---
name: cdx
description: Say "hi" with a \ backslash.
codex-model: gpt-test
codex-sandbox: read-only
---

# Cdx

Body line.

---

After a rule.
AGENT
}

@test "given an agent with codex-model and codex-sandbox, when converting to Codex, then the TOML matches exactly with escaped description" {
  codex_fixture
  sync_run
  [ "$status" -eq 0 ]
  cat > "$BATS_TEST_TMPDIR/expected.toml" <<'EXPECTED'
# Generated from .claude/agents/cdx.md by scripts/sync-agent-files.sh. Edit that file instead.
name = "cdx"
description = "Say \"hi\" with a \\ backslash."
model = "gpt-test"
sandbox_mode = "read-only"
developer_instructions = '''
# Cdx

Body line.

---

After a rule.
'''
EXPECTED
  diff "$BATS_TEST_TMPDIR/expected.toml" "$REPO/.codex/agents/cdx.toml"
}

@test "given an agent without codex fields, when converting to Codex, then only name, description and instructions are written" {
  sync_run
  [ "$status" -eq 0 ]
  cat > "$BATS_TEST_TMPDIR/expected.toml" <<'EXPECTED'
# Generated from .claude/agents/beta.md by scripts/sync-agent-files.sh. Edit that file instead.
name = "beta"
description = "Second fixture agent without tools or tool-specific models."
developer_instructions = '''
# Beta

Beta body line.
'''
EXPECTED
  diff "$BATS_TEST_TMPDIR/expected.toml" "$REPO/.codex/agents/beta.toml"
}

@test "given a quoted description in the source, when converting to Codex, then it is unquoted before escaping" {
  printf -- '---\nname: q\ndescription: "Quoted one"\n---\n\nBody.\n' > "$REPO/.claude/agents/q.md"
  sync_run
  [ "$status" -eq 0 ]
  grep -qx 'description = "Quoted one"' "$REPO/.codex/agents/q.toml"
}

@test "given an invalid codex-sandbox, when syncing, then it fails naming the source and writes nothing" {
  printf -- '---\nname: bad\ndescription: Bad.\ncodex-sandbox: full\n---\n\nBody.\n' > "$REPO/.claude/agents/bad.md"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/bad.md: codex-sandbox must be read-only, workspace-write or danger-full-access"* ]]
  [ ! -e "$REPO/.codex" ]
  [ ! -e "$REPO/.agents" ]
  [ ! -e "$REPO/.github" ]
}

@test "given an invalid codex-sandbox, when running --check, then it fails with the same message" {
  printf -- '---\nname: bad\ndescription: Bad.\ncodex-sandbox: Read-Only\n---\n\nBody.\n' > "$REPO/.claude/agents/bad.md"
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/bad.md: codex-sandbox must be read-only, workspace-write or danger-full-access"* ]]
  [ ! -e "$REPO/.codex" ]
}

@test "given each valid codex-sandbox value, when converting, then it is copied as sandbox_mode" {
  for m in read-only workspace-write danger-full-access; do
    printf -- '---\nname: s-%s\ndescription: S.\ncodex-sandbox: %s\n---\n\nBody.\n' "$m" "$m" > "$REPO/.claude/agents/s-$m.md"
  done
  sync_run
  [ "$status" -eq 0 ]
  for m in read-only workspace-write danger-full-access; do
    grep -qx "sandbox_mode = \"$m\"" "$REPO/.codex/agents/s-$m.toml"
  done
}

MSG_EFFORT='codex-reasoning-effort must be low, medium, high, xhigh, max or ultra'

@test "given codex-reasoning-effort with model and sandbox, when converting to Codex, then model_reasoning_effort sits with them before developer_instructions and the TOML parses" {
  printf -- '---\nname: eff\ndescription: E.\ncodex-model: gpt-test\ncodex-sandbox: read-only\ncodex-reasoning-effort: high\n---\n\nBody.\n' > "$REPO/.claude/agents/eff.md"
  sync_run
  [ "$status" -eq 0 ]
  cat > "$BATS_TEST_TMPDIR/expected.toml" <<'EXPECTED'
# Generated from .claude/agents/eff.md by scripts/sync-agent-files.sh. Edit that file instead.
name = "eff"
description = "E."
model = "gpt-test"
sandbox_mode = "read-only"
model_reasoning_effort = "high"
developer_instructions = '''
Body.
'''
EXPECTED
  diff "$BATS_TEST_TMPDIR/expected.toml" "$REPO/.codex/agents/eff.toml"
  python3 -I -c 'import sys, tomllib; d = tomllib.load(open(sys.argv[1], "rb")); assert d["model_reasoning_effort"] == "high"' "$REPO/.codex/agents/eff.toml"
}

@test "given each valid codex-reasoning-effort value, when converting, then it is copied as model_reasoning_effort" {
  for v in low medium high xhigh max ultra; do
    printf -- '---\nname: e-%s\ndescription: E.\ncodex-reasoning-effort: %s\n---\n\nBody.\n' "$v" "$v" > "$REPO/.claude/agents/e-$v.md"
  done
  sync_run
  [ "$status" -eq 0 ]
  for v in low medium high xhigh max ultra; do
    grep -qx "model_reasoning_effort = \"$v\"" "$REPO/.codex/agents/e-$v.toml"
  done
}

@test "given a quoted codex-reasoning-effort, when converting, then the quotes are tolerated" {
  printf -- '---\nname: qe\ndescription: E.\ncodex-reasoning-effort: "medium"\n---\n\nBody.\n' > "$REPO/.claude/agents/qe.md"
  sync_run
  [ "$status" -eq 0 ]
  grep -qx 'model_reasoning_effort = "medium"' "$REPO/.codex/agents/qe.toml"
}

@test "given no codex-reasoning-effort, when converting, then no model_reasoning_effort line is written" {
  sync_run
  [ "$status" -eq 0 ]
  [ -f "$REPO/.codex/agents/alpha.toml" ]
  run ! grep -q 'model_reasoning_effort' "$REPO/.codex/agents/alpha.toml"
}

@test "given codex-reasoning-effort, when converting to Antigravity and Copilot, then it is not copied" {
  printf -- '---\nname: eff\ndescription: E.\ncodex-reasoning-effort: high\n---\n\nBody.\n' > "$REPO/.claude/agents/eff.md"
  sync_run
  [ "$status" -eq 0 ]
  grep -q 'model_reasoning_effort' "$REPO/.codex/agents/eff.toml"
  [ -f "$REPO/.agents/agents/eff.md" ]
  [ -f "$REPO/.github/agents/eff.agent.md" ]
  run ! grep -rqi 'reasoning' "$REPO/.agents/agents/eff.md" "$REPO/.github/agents/eff.agent.md"
}

@test "given an invalid codex-reasoning-effort, when syncing, then it fails naming the source and writes nothing" {
  printf -- '---\nname: bad\ndescription: Bad.\ncodex-reasoning-effort: extreme\n---\n\nBody.\n' > "$REPO/.claude/agents/bad.md"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/bad.md: $MSG_EFFORT"* ]]
  [ ! -e "$REPO/.codex" ]
  [ ! -e "$REPO/.agents" ]
  [ ! -e "$REPO/.github" ]
}

@test "given an invalid codex-reasoning-effort, when running --check, then it fails with the same message" {
  printf -- '---\nname: bad\ndescription: Bad.\ncodex-reasoning-effort: High\n---\n\nBody.\n' > "$REPO/.claude/agents/bad.md"
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/bad.md: $MSG_EFFORT"* ]]
  [ ! -e "$REPO/.codex" ]
}

@test "given a hand-written .codex/config.toml, when syncing and checking, then it is left byte-identical and never mentioned" {
  sync_run
  [ "$status" -eq 0 ]
  printf '# Loads only for trusted projects.\nsandbox_mode = "workspace-write"\napproval_policy = "on-request"\n' > "$REPO/.codex/config.toml"
  cp "$REPO/.codex/config.toml" "$BATS_TEST_TMPDIR/config.before"
  sync_run
  [ "$status" -eq 0 ]
  [[ "$output$stderr" != *"config.toml"* ]]
  cmp "$BATS_TEST_TMPDIR/config.before" "$REPO/.codex/config.toml"
  sync_run --check
  [ "$status" -eq 0 ]
  [[ "$output$stderr" != *"config.toml"* ]]
  cmp "$BATS_TEST_TMPDIR/config.before" "$REPO/.codex/config.toml"
}

@test "given a body containing triple single quotes, when syncing, then it fails and writes nothing" {
  printf -- "---\nname: tq\ndescription: Tq.\n---\n\nBody with ''' inside.\n" > "$REPO/.claude/agents/tq.md"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/tq.md: body contains ''' which cannot be written to Codex TOML"* ]]
  [ ! -e "$REPO/.codex" ]
  [ ! -e "$REPO/.agents" ]
}

@test "given a body containing triple single quotes, when running --check, then it fails the same way" {
  printf -- "---\nname: tq\ndescription: Tq.\n---\n\nBody with ''' inside.\n" > "$REPO/.claude/agents/tq.md"
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/tq.md: body contains ''' which cannot be written to Codex TOML"* ]]
}

@test "given missing generated files, when running --check, then Codex files are reported out of date and not written" {
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".codex/agents/alpha.toml is out of date. Run scripts/sync-agent-files.sh"* ]]
  [ ! -e "$REPO/.codex" ]
}

@test "given a source edit, when running --check, then the stale Codex file is reported" {
  sync_run
  edit_desc alpha
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".codex/agents/alpha.toml is out of date."* ]]
  [[ "$stderr" != *"beta.toml"* ]]
}

@test "given a hand-edited Codex file, when syncing, then it refuses and keeps the edit" {
  sync_run
  g add -A && g commit -q -m gen
  echo "# hand edit" >> "$REPO/.codex/agents/alpha.toml"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".codex/agents/alpha.toml is generated from .claude/agents/alpha.md and was edited by hand."* ]]
  [[ "$stderr" == *"git checkout HEAD -- .codex/agents/alpha.toml"* ]]
  grep -q "hand edit" "$REPO/.codex/agents/alpha.toml"
}

@test "given a generated agent whose source was deleted, when syncing, then its Codex file is removed too" {
  sync_run
  g add -A && g commit -q -m gen
  rm "$REPO/.claude/agents/beta.md"
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".codex/agents/beta.toml is stale (its source was removed). Run scripts/sync-agent-files.sh"* ]]
  [ -e "$REPO/.codex/agents/beta.toml" ]
  sync_run
  [ "$status" -eq 0 ]
  [[ "$output" == *"Removed .codex/agents/beta.toml"* ]]
  [ ! -e "$REPO/.codex/agents/beta.toml" ]
  [ -e "$REPO/.codex/agents/alpha.toml" ]
}

@test "given a stale Codex file with hand edits, when syncing, then it refuses and says its source was removed" {
  sync_run
  g add -A && g commit -q -m gen
  rm "$REPO/.claude/agents/beta.md"
  echo "# hand edit" >> "$REPO/.codex/agents/beta.toml"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".codex/agents/beta.toml was generated from .claude/agents/beta.md, which was removed, and has hand edits."* ]]
  [ -e "$REPO/.codex/agents/beta.toml" ]
}

@test "given a hand-written Codex file without the marker, when syncing, then it is left alone" {
  sync_run
  mkdir -p "$REPO/.codex/agents"
  printf 'name = "mine"\ndescription = "Mine."\ndeveloper_instructions = """Mine."""\n' > "$REPO/.codex/agents/mine.toml"
  sync_run
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -e "$REPO/.codex/agents/mine.toml" ]
  sync_run --check
  [ "$status" -eq 0 ]
}

@test "given no generated files yet, when syncing with --staged, then Codex files are added to the index" {
  sync_run --staged
  [ "$status" -eq 0 ]
  g ls-files --error-unmatch .codex/agents/alpha.toml .codex/agents/beta.toml
}

@test "given a stale agent removed with --staged, when syncing, then its Codex file leaves the index" {
  sync_run --staged
  g commit -q -m gen
  g rm -q .claude/agents/beta.md
  sync_run --staged
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/.codex/agents/beta.toml" ]
  run g ls-files .codex
  [[ "$output" != *beta* ]]
  [[ "$output" == *alpha.toml* ]]
}

# --- validation and marker hardening ----------------------------------------

@test "given a hand-written agent whose first line looks like a TOML marker, when syncing, then it is left alone" {
  sync_run
  printf '# Generated from y by scripts/sync-agent-files.sh\nMine.\n' > "$REPO/.agents/agents/x.md"
  g add -A
  g commit -q -m "add hand-written agent"
  sync_run
  [ "$status" -eq 0 ]
  [[ "$output" != *"x.md"* ]]
  [ -e "$REPO/.agents/agents/x.md" ]
  sync_run --check
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"x.md"* ]]
}

@test "given a CRLF source, when syncing, then the Codex TOML is valid" {
  printf -- '---\r\nname: crlf\r\ndescription: Crlf one.\r\n---\r\n\r\nBody.\r\n' > "$REPO/.claude/agents/crlf.md"
  sync_run
  [ "$status" -eq 0 ]
  run python3 -c 'import tomllib,sys;tomllib.load(open(sys.argv[1],"rb"))' "$REPO/.codex/agents/crlf.toml"
  [ "$status" -eq 0 ]
}

@test "given a source without a description, when syncing, then it fails and writes nothing" {
  printf -- '---\nname: nd\n---\n\nBody.\n' > "$REPO/.claude/agents/nd.md"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/nd.md: frontmatter must set name and description"* ]]
  [ ! -e "$REPO/.codex" ]
  [ ! -e "$REPO/.agents" ]
}

@test "given a source without frontmatter, when running --check, then it fails the same way" {
  printf 'Just a body.\n' > "$REPO/.claude/agents/nf.md"
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/nf.md: frontmatter must set name and description"* ]]
}

@test "given a description with a control character, when syncing, then it fails and writes nothing" {
  printf -- '---\nname: cc\ndescription: Bad \001 char.\n---\n\nBody.\n' > "$REPO/.claude/agents/cc.md"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/cc.md: description contains control characters"* ]]
  [ ! -e "$REPO/.codex" ]
}

@test "given an empty body, when syncing, then it fails and writes nothing" {
  printf -- '---\nname: eb\ndescription: Eb.\n---\n\n\n' > "$REPO/.claude/agents/eb.md"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/eb.md: body is empty"* ]]
  [ ! -e "$REPO/.codex" ]
}

# --- per-tool plugin text ---------------------------------------------------

# Write a fixture agent "gamma" whose body is the given text.
write_gamma() { # $1 = body text, $2 = optional description
  cat > "$REPO/.claude/agents/gamma.md" <<AGENT
---
name: gamma
description: ${2:-Third fixture agent.}
model: sonnet
---

# Gamma

$1
AGENT
}

@test "given a Plugins sentence with Claude-only names, when converting to Antigravity, then the four names are dropped and the rest keep their order" {
  write_gamma 'Review for spec compliance. Plugins: Superpowers, Code Review, PR Review Toolkit, Remember.'
  sync_run
  [ "$status" -eq 0 ]
  grep -Fxq 'Review for spec compliance. Plugins: Superpowers, Remember.' "$REPO/.agents/agents/gamma.md"
  run ! grep -Eq 'Code Review|PR Review Toolkit' "$REPO/.agents/agents/gamma.md"
}

@test "given a Plugins sentence with Claude-only names, when converting to Codex, then the four names are dropped and the TOML stays valid" {
  write_gamma 'Review for spec compliance. Plugins: Superpowers, Code Simplifier, Commit Commands, Remember.'
  sync_run
  [ "$status" -eq 0 ]
  grep -Fxq 'Review for spec compliance. Plugins: Superpowers, Remember.' "$REPO/.codex/agents/gamma.toml"
  run ! grep -Eq 'Code Simplifier|Commit Commands' "$REPO/.codex/agents/gamma.toml"
  python3 -c 'import sys, tomllib; tomllib.load(open(sys.argv[1], "rb"))' "$REPO/.codex/agents/gamma.toml"
}

@test "given a Plugins sentence with Claude-only names, when converting to Copilot, then all names are kept" {
  write_gamma 'Review for spec compliance. Plugins: Superpowers, Code Review, PR Review Toolkit, Code Simplifier, Commit Commands, Remember.'
  sync_run
  [ "$status" -eq 0 ]
  grep -Fxq 'Review for spec compliance. Plugins: Superpowers, Code Review, PR Review Toolkit, Code Simplifier, Commit Commands, Remember.' "$REPO/.github/agents/gamma.agent.md"
}

@test "given a Plugins sentence where every name is dropped, when converting to Antigravity and Codex, then the sentence and its leading space are removed" {
  write_gamma 'Do X. Plugins: Code Review, Commit Commands.'
  sync_run
  [ "$status" -eq 0 ]
  grep -Fxq 'Do X.' "$REPO/.agents/agents/gamma.md"
  grep -Fxq 'Do X.' "$REPO/.codex/agents/gamma.toml"
  run ! grep -q 'Plugins' "$REPO/.agents/agents/gamma.md"
  run ! grep -q 'Plugins' "$REPO/.codex/agents/gamma.toml"
  grep -Fxq 'Do X. Plugins: Code Review, Commit Commands.' "$REPO/.github/agents/gamma.agent.md"
}

@test "given a line that is only a Plugins sentence of dropped names, when converting to Antigravity and Codex, then the empty line is removed" {
  write_gamma 'Plugins: Code Review, PR Review Toolkit.

Final line.'
  sync_run
  [ "$status" -eq 0 ]
  run ! grep -q 'Plugins' "$REPO/.agents/agents/gamma.md"
  run ! grep -q 'Plugins' "$REPO/.codex/agents/gamma.toml"
  run cat "$REPO/.agents/agents/gamma.md"
  [[ "$output" == *$'# Gamma\n\nFinal line.'* ]]
  run cat "$REPO/.codex/agents/gamma.toml"
  [[ "$output" == *$'# Gamma\n\nFinal line.'* ]]
}

@test "given lines without a Plugins sentence or with unknown names, when converting, then they are left as they are in every output" {
  write_gamma 'Mention Code Review in prose only.
Plugins: Superpowers, Foo.'
  sync_run
  [ "$status" -eq 0 ]
  for f in .agents/agents/gamma.md .github/agents/gamma.agent.md .codex/agents/gamma.toml; do
    grep -Fxq 'Mention Code Review in prose only.' "$REPO/$f"
    grep -Fxq 'Plugins: Superpowers, Foo.' "$REPO/$f"
  done
}

@test "given a description that mentions dropped plugins, when converting, then only the body is filtered" {
  write_gamma 'Body. Plugins: Superpowers, Code Review.' 'Uses Plugins: Code Review, Remember.'
  sync_run
  [ "$status" -eq 0 ]
  grep -Fxq 'description: Uses Plugins: Code Review, Remember.' "$REPO/.agents/agents/gamma.md"
  grep -Fxq 'description = "Uses Plugins: Code Review, Remember."' "$REPO/.codex/agents/gamma.toml"
  grep -Fxq 'Body. Plugins: Superpowers.' "$REPO/.agents/agents/gamma.md"
  grep -Fxq 'Body. Plugins: Superpowers.' "$REPO/.codex/agents/gamma.toml"
}

@test "given a body that is only dropped plugins, when syncing, then it fails and writes nothing" {
  printf -- '---\nname: op\ndescription: Op.\n---\n\nPlugins: Code Review, Commit Commands.\n' > "$REPO/.claude/agents/op.md"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/op.md: body is empty after removing Claude-only plugins"* ]]
  [ ! -e "$REPO/.codex" ]
  [ ! -e "$REPO/.agents" ]
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"body is empty after removing Claude-only plugins"* ]]
}

@test "given a Plugins-only line after a non-blank line, when converting, then the paragraphs do not merge" {
  write_gamma 'Intro line
Plugins: Code Review.

Next para'
  sync_run
  [ "$status" -eq 0 ]
  run cat "$REPO/.agents/agents/gamma.md"
  [[ "$output" == *$'Intro line\n\nNext para'* ]]
  run cat "$REPO/.codex/agents/gamma.toml"
  [[ "$output" == *$'Intro line\n\nNext para'* ]]
}

@test "given an indented Plugins-only line of dropped names, when converting, then no whitespace-only line is left" {
  write_gamma '  Plugins: Commit Commands.

Final line.'
  sync_run
  [ "$status" -eq 0 ]
  run grep -Eq '^[ 	]+$' "$REPO/.agents/agents/gamma.md"
  [ "$status" -ne 0 ]
  run grep -Eq '^[ 	]+$' "$REPO/.codex/agents/gamma.toml"
  [ "$status" -ne 0 ]
}

# --- disallowedTools --------------------------------------------------------

# Write a fixture agent "delta" with the given extra frontmatter lines.
write_delta() { # $@ = frontmatter lines
  { printf -- '---\nname: delta\ndescription: Fourth fixture agent.\n'
    for l in "$@"; do printf '%s\n' "$l"; done
    printf -- '---\n\nDelta body.\n'; } > "$REPO/.claude/agents/delta.md"
}

# Print the Antigravity tool names of an agent, one per line.
ag_tools() { # $1 = agent name
  sed -n '/^tools:/,/^---$/p' "$REPO/.agents/agents/$1.md" | sed '1d;$d' | sed 's/^  - //'
}

@test "given no tools line and disallowedTools, when converting to Antigravity, then the full list minus the mapped entries remains in order" {
  write_delta 'disallowedTools: Write, Edit, NotebookEdit'
  sync_run
  [ "$status" -eq 0 ]
  [ "$(ag_tools delta)" = "$(printf 'run_command\nread_file\nsearch_web')" ]
}

@test "given a tools line and disallowedTools, when converting to Antigravity, then the mapped tools minus the disallowed remain" {
  write_delta 'tools: Bash, Read, Write, Edit' 'disallowedTools: Edit'
  sync_run
  [ "$status" -eq 0 ]
  [ "$(ag_tools delta)" = "$(printf 'run_command\nread_file\nwrite_file')" ]
}

@test "given no tools line and disallowedTools, when converting to Copilot, then it emits the full alias list minus the mapped disallowed aliases" {
  write_delta 'disallowedTools: Write, Edit, NotebookEdit'
  sync_run
  [ "$status" -eq 0 ]
  grep -Fxq 'tools: ["execute", "read", "search", "agent", "web", "todo", "github/*"]' "$REPO/.github/agents/delta.agent.md"
}

@test "given disallowedTools Bash, Glob, Task and TodoWrite and no tools line, when converting to Copilot, then execute, search, agent and todo are removed" {
  write_delta 'disallowedTools: Bash, Glob, Task, TodoWrite'
  sync_run
  [ "$status" -eq 0 ]
  grep -Fxq 'tools: ["read", "edit", "web", "github/*"]' "$REPO/.github/agents/delta.agent.md"
}

@test "given disallowedTools Grep, WebSearch and Read and no tools line, when converting to Copilot, then search, web and read are removed" {
  write_delta 'disallowedTools: Grep, WebSearch, Read'
  sync_run
  [ "$status" -eq 0 ]
  grep -Fxq 'tools: ["execute", "edit", "agent", "todo", "github/*"]' "$REPO/.github/agents/delta.agent.md"
}

@test "given a tools line and disallowedTools, when converting to Copilot, then the mapped tools minus the disallowed are emitted with no extra aliases" {
  write_delta 'tools: Bash, Read, Write, Edit, Grep' 'disallowedTools: Write, Edit'
  sync_run
  [ "$status" -eq 0 ]
  grep -Fxq 'tools: ["execute", "read", "search"]' "$REPO/.github/agents/delta.agent.md"
}

@test "given no disallowedTools, when converting, then the Copilot tools line is unchanged and the Antigravity list is the full list" {
  sync_run
  [ "$status" -eq 0 ]
  run ! grep -q '^tools:' "$REPO/.github/agents/beta.agent.md"
  grep -Fxq 'tools: ["execute", "read", "edit", "search"]' "$REPO/.github/agents/alpha.agent.md"
  [ "$(ag_tools beta)" = "$(printf 'run_command\nread_file\nwrite_file\nedit_file\nsearch_web')" ]
}

@test "given a disallowedTools entry with no equivalent in a target, when converting, then it removes nothing there and warns about nothing" {
  write_delta 'disallowedTools: WebFetch'
  sync_run
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"delta"* ]]
  [ "$(ag_tools delta)" = "$(printf 'run_command\nread_file\nwrite_file\nedit_file\nsearch_web')" ]
  grep -Fxq 'tools: ["execute", "read", "edit", "search", "agent", "todo", "github/*"]' "$REPO/.github/agents/delta.agent.md"
}

@test "given disallowedTools, when converting to Codex, then it is ignored and the line appears in no generated file" {
  write_delta 'codex-sandbox: read-only' 'disallowedTools: Write, Edit'
  sync_run
  [ "$status" -eq 0 ]
  grep -Fxq 'sandbox_mode = "read-only"' "$REPO/.codex/agents/delta.toml"
  grep -Fxq 'Delta body.' "$REPO/.codex/agents/delta.toml"
  for f in .agents/agents/delta.md .github/agents/delta.agent.md .codex/agents/delta.toml; do
    [ -f "$REPO/$f" ]
    run ! grep -q 'disallowedTools' "$REPO/$f"
  done
}

@test "given disallowedTools that removes every Antigravity tool, when syncing, then it fails naming the source and target and writes nothing" {
  write_delta 'tools: Bash, Glob' 'disallowedTools: Bash'
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/delta.md: disallowedTools removes every tool for antigravity"* ]]
  [ -z "$output" ]
  [ ! -e "$REPO/.agents" ]
  [ ! -e "$REPO/.github" ]
  [ ! -e "$REPO/.codex" ]
}

@test "given disallowedTools that removes every tool, when running --check, then it fails with the same message and writes nothing" {
  write_delta 'tools: Write' 'disallowedTools: Write, Edit'
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/delta.md: disallowedTools removes every tool for antigravity"* ]]
  [ ! -e "$REPO/.agents" ]
}

@test "given disallowedTools that removes every tool, when running --staged, then it fails with the same message and writes nothing" {
  write_delta 'tools: Write' 'disallowedTools: Write'
  g add -A
  sync_run --staged
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/delta.md: disallowedTools removes every tool for antigravity"* ]]
  [ ! -e "$REPO/.agents" ]
}

# --- malformed disallowedTools ----------------------------------------------

@test "given a malformed disallowedTools value, when syncing, then it fails with the list message and writes nothing" {
  msg=".claude/agents/delta.md: disallowedTools must be a comma-separated list of tool names"
  for v in '[Write, Edit, NotebookEdit]' "'Write', 'Edit'" '' 'Write,, Edit'; do
    write_delta "disallowedTools: $v"
    sync_run
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"$msg"* ]]
    [ ! -e "$REPO/.agents" ]
    [ ! -e "$REPO/.codex" ]
  done
}

@test "given a multi-line YAML list for disallowedTools, when running --check, then it fails with the list message" {
  write_delta 'disallowedTools:' '  - Write' '  - Edit'
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/agents/delta.md: disallowedTools must be a comma-separated list of tool names"* ]]
}

@test "given lower-case disallowedTools names, when converting, then the mapped tools are removed in both outputs" {
  write_delta 'disallowedTools: write, edit'
  sync_run
  [ "$status" -eq 0 ]
  [ "$(ag_tools delta)" = "$(printf 'run_command\nread_file\nsearch_web')" ]
  grep -Fxq 'tools: ["execute", "read", "search", "agent", "web", "todo", "github/*"]' "$REPO/.github/agents/delta.agent.md"
}

# --- skills -----------------------------------------------------------------

SKILL_MARKER='<!-- Generated from .agents/skills/foo/SKILL.md by scripts/sync-agent-files.sh. Edit that file instead. -->'

# Write .agents/skills/<name>/SKILL.md from stdin.
write_skill() { # $1 = skill name
  mkdir -p "$REPO/.agents/skills/$1"
  cat > "$REPO/.agents/skills/$1/SKILL.md"
}

# A valid skill named foo, with an extra frontmatter key and extra blank lines before the body.
write_foo() {
  write_skill foo <<'SKILL'
---
name: foo
description: Foo skill.
allowed-tools: Bash
---


# Foo

Foo body line.
SKILL
}

@test "given a skill source, when syncing, then it is copied to .claude/skills with the marker after the frontmatter and exact content" {
  write_foo
  sync_run
  [ "$status" -eq 0 ]
  [[ "$output" == *"Updated .claude/skills/foo/SKILL.md"* ]]
  printf -- '---\nname: foo\ndescription: Foo skill.\nallowed-tools: Bash\n---\n\n%s\n\n# Foo\n\nFoo body line.\n' "$SKILL_MARKER" > "$BATS_TEST_TMPDIR/expected"
  run diff "$BATS_TEST_TMPDIR/expected" "$REPO/.claude/skills/foo/SKILL.md"
  [ "$status" -eq 0 ]
}

@test "given a CRLF skill source, when syncing, then the generated skill has no carriage returns and the same content" {
  mkdir -p "$REPO/.agents/skills/foo"
  printf -- '---\r\nname: foo\r\ndescription: Foo skill.\r\n---\r\n\r\n# Foo\r\n' > "$REPO/.agents/skills/foo/SKILL.md"
  sync_run
  [ "$status" -eq 0 ]
  printf -- '---\nname: foo\ndescription: Foo skill.\n---\n\n%s\n\n# Foo\n' "$SKILL_MARKER" > "$BATS_TEST_TMPDIR/expected"
  run diff "$BATS_TEST_TMPDIR/expected" "$REPO/.claude/skills/foo/SKILL.md"
  [ "$status" -eq 0 ]
}

@test "given a skill, when syncing twice, then the second run prints nothing" {
  write_foo
  sync_run
  [ -f "$REPO/.claude/skills/foo/SKILL.md" ]
  sync_run
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "given a skill without frontmatter, when syncing, then it fails naming the source and writes nothing" {
  write_skill foo <<'SKILL'
# Foo

No frontmatter.
SKILL
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/skills/foo/SKILL.md: skill frontmatter must set name (matching its folder) and description"* ]]
  [ -z "$output" ]
  [ ! -e "$REPO/.claude/skills" ]
  [ ! -e "$REPO/.agents/agents" ]
}

@test "given a skill whose name differs from its folder, when syncing, then it fails with the frontmatter message and writes nothing" {
  write_skill foo <<'SKILL'
---
name: other
description: Foo skill.
---

Body.
SKILL
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/skills/foo/SKILL.md: skill frontmatter must set name (matching its folder) and description"* ]]
  [ ! -e "$REPO/.claude/skills" ]
  [ ! -e "$REPO/.agents/agents" ]
}

@test "given a skill with an empty description, when running --check, then it fails with the frontmatter message" {
  write_skill foo <<'SKILL'
---
name: foo
description:
---

Body.
SKILL
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/skills/foo/SKILL.md: skill frontmatter must set name (matching its folder) and description"* ]]
  [ ! -e "$REPO/.claude/skills" ]
}

@test "given an invalid skill, when syncing with --staged, then it fails and stages nothing" {
  write_skill foo <<'SKILL'
---
name: wrong
description: Foo.
---

Body.
SKILL
  g add -A
  sync_run --staged
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/skills/foo/SKILL.md: skill frontmatter must set name (matching its folder) and description"* ]]
  [ -z "$(g diff --cached --name-only -- .claude/skills .agents/agents)" ]
}

@test "given an invalid skill and a stale agent output, when syncing, then nothing is rewritten" {
  sync_run
  g add -A && g commit -q -m gen
  edit_desc alpha
  write_skill foo <<'SKILL'
---
name: foo
---

Body.
SKILL
  sync_run
  [ "$status" -eq 1 ]
  [ -z "$(g status --porcelain -- .agents/agents .github .codex .claude/skills)" ]
  run ! grep -q 'Changed description' "$REPO/.agents/agents/alpha.md"
}

@test "given other files in a skill folder, when syncing, then each is not copied, warned about on stderr, and the sync succeeds" {
  write_foo
  mkdir -p "$REPO/.agents/skills/foo/scripts"
  echo 'echo hi' > "$REPO/.agents/skills/foo/scripts/run.sh"
  echo 'notes' > "$REPO/.agents/skills/foo/notes.md"
  sync_run
  [ "$status" -eq 0 ]
  [[ "$stderr" == *".agents/skills/foo/scripts/run.sh: only SKILL.md is copied to .claude/skills"* ]]
  [[ "$stderr" == *".agents/skills/foo/notes.md: only SKILL.md is copied to .claude/skills"* ]]
  [ -f "$REPO/.claude/skills/foo/SKILL.md" ]
  [ ! -e "$REPO/.claude/skills/foo/notes.md" ]
  [ ! -e "$REPO/.claude/skills/foo/scripts" ]
}

@test "given a repo without .agents/skills, when syncing, then no .claude/skills folder is created" {
  sync_run
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/.agents/skills" ]
  [ ! -e "$REPO/.claude/skills" ]
}

@test "given a skill with no generated copy, when running --check, then it exits 1 saying it is out of date" {
  sync_run
  g add -A && g commit -q -m gen
  write_foo
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/skills/foo/SKILL.md is out of date. Run scripts/sync-agent-files.sh"* ]]
  [ ! -e "$REPO/.claude/skills" ]
}

@test "given an edited skill source, when running --check, then the generated copy is reported out of date" {
  write_foo
  sync_run
  sed 's/^description: .*/description: Changed./' "$REPO/.agents/skills/foo/SKILL.md" > "$BATS_TEST_TMPDIR/s.new"
  mv "$BATS_TEST_TMPDIR/s.new" "$REPO/.agents/skills/foo/SKILL.md"
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/skills/foo/SKILL.md is out of date."* ]]
}

@test "given a synced skill, when running --check, then it exits 0 and prints nothing" {
  write_foo
  sync_run
  [ -f "$REPO/.claude/skills/foo/SKILL.md" ]
  sync_run --check
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -z "$stderr" ]
}

@test "given a generated skill whose source was removed, when running --check, then it exits 1 saying it is stale and keeps the file" {
  write_foo
  sync_run
  rm -r "$REPO/.agents/skills"
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/skills/foo/SKILL.md is stale (its source was removed). Run scripts/sync-agent-files.sh"* ]]
  [ -e "$REPO/.claude/skills/foo/SKILL.md" ]
}

@test "given a generated skill whose source was removed, when syncing, then the file and its empty folder are removed" {
  write_foo
  sync_run
  g add -A && g commit -q -m gen
  rm -r "$REPO/.agents/skills"
  sync_run
  [ "$status" -eq 0 ]
  [[ "$output" == *"Removed .claude/skills/foo/SKILL.md"* ]]
  [ ! -e "$REPO/.claude/skills/foo/SKILL.md" ]
  [ ! -e "$REPO/.claude/skills/foo" ]
}

@test "given an unstaged hand edit to a generated skill, when syncing, then it refuses naming the source and a git checkout hint and keeps the edit" {
  write_foo
  sync_run
  g add -A && g commit -q -m gen
  echo "hand edit" >> "$REPO/.claude/skills/foo/SKILL.md"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/skills/foo/SKILL.md is generated from .agents/skills/foo/SKILL.md and was edited by hand."* ]]
  [[ "$stderr" == *"git checkout HEAD -- .claude/skills/foo/SKILL.md"* ]]
  grep -q "hand edit" "$REPO/.claude/skills/foo/SKILL.md"
}

@test "given a staged hand edit to a generated skill, when syncing with --staged, then it refuses with exit 1" {
  write_foo
  sync_run
  g add -A && g commit -q -m gen
  echo "hand edit" >> "$REPO/.claude/skills/foo/SKILL.md"
  g add .claude/skills/foo/SKILL.md
  sync_run --staged
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/skills/foo/SKILL.md is generated from .agents/skills/foo/SKILL.md and was edited by hand."* ]]
}

@test "given a staged skill source, when syncing with --staged, then the generated skill is written and staged from the index" {
  write_foo
  g add .agents/skills/foo/SKILL.md
  printf '\nUnstaged tail.\n' >> "$REPO/.agents/skills/foo/SKILL.md"
  sync_run --staged
  [ "$status" -eq 0 ]
  g show ":.claude/skills/foo/SKILL.md" | grep -Fxq "$SKILL_MARKER"
  run ! grep -q 'Unstaged tail' "$REPO/.claude/skills/foo/SKILL.md"
  [ -n "$(g diff --cached --name-only -- .claude/skills/foo/SKILL.md)" ]
}

@test "given a staged skill removal, when syncing with --staged, then the generated skill is removed from the index" {
  write_foo
  sync_run
  [ -f "$REPO/.claude/skills/foo/SKILL.md" ]
  g add -A && g commit -q -m gen
  g rm -q -r .agents/skills
  sync_run --staged
  [ "$status" -eq 0 ]
  [ -z "$(g ls-files -- .claude/skills)" ]
}

@test "given a hand-written skill with no marker and no source, when syncing in every mode, then it is left alone" {
  mkdir -p "$REPO/.claude/skills/manual"
  printf -- '---\nname: manual\ndescription: By hand.\n---\n\nHand body.\n' > "$REPO/.claude/skills/manual/SKILL.md"
  cp "$REPO/.claude/skills/manual/SKILL.md" "$BATS_TEST_TMPDIR/manual.orig"
  g add -A && g commit -q -m "chore: manual skill"
  sync_run
  [ "$status" -eq 0 ]
  [[ "$output" != *"manual"* ]]
  sync_run --check
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"manual"* ]]
  sync_run --staged
  [ "$status" -eq 0 ]
  [[ "$output" != *"Removed"* ]]
  run diff "$BATS_TEST_TMPDIR/manual.orig" "$REPO/.claude/skills/manual/SKILL.md"
  [ "$status" -eq 0 ]
  [ -n "$(g ls-files -- .claude/skills/manual/SKILL.md)" ]
}

# --- scoped rules (.claude/rules -> .agents/rules) ---------------------------

# Write .claude/rules/<name>.md from stdin.
write_rule() { # $1 = rule name
  mkdir -p "$REPO/.claude/rules"
  cat > "$REPO/.claude/rules/$1.md"
}

# The generated-file marker line of a rule.
rule_marker() { # $1 = rule name
  printf '<!-- Generated from .claude/rules/%s.md by scripts/sync-agent-files.sh. Edit that file instead. -->' "$1"
}

# A rule with two paths (one quoted, one not), a description and a body.
write_bats_rule() {
  write_rule bats <<'RULE'
---
description: Conventions for bats tests.
paths:
  - "test/**/*.bats"
  - test/test_helper.bash
---

# Bats

Use run !.
RULE
}

@test "given a rule with paths and a description, when syncing, then Antigravity gets trigger glob, one globs string, the description, the marker and the body" {
  write_bats_rule
  sync_run
  [ "$status" -eq 0 ]
  [[ "$output" == *"Updated .agents/rules/bats.md"* ]]
  printf -- '---\ntrigger: glob\nglobs: "test/**/*.bats, test/test_helper.bash"\ndescription: "Conventions for bats tests."\n---\n\n%s\n\n# Bats\n\nUse run !.\n' "$(rule_marker bats)" > "$BATS_TEST_TMPDIR/expected"
  run diff "$BATS_TEST_TMPDIR/expected" "$REPO/.agents/rules/bats.md"
  [ "$status" -eq 0 ]
}

@test "given a rule with a single quoted path and no description, when syncing, then globs holds that path and no description line is written" {
  write_rule one <<'RULE'
---
paths:
  - "src/**/*.ts"
---

Body.
RULE
  sync_run
  [ "$status" -eq 0 ]
  printf -- '---\ntrigger: glob\nglobs: "src/**/*.ts"\n---\n\n%s\n\nBody.\n' "$(rule_marker one)" > "$BATS_TEST_TMPDIR/expected"
  run diff "$BATS_TEST_TMPDIR/expected" "$REPO/.agents/rules/one.md"
  [ "$status" -eq 0 ]
}

@test "given a rule with three paths, when syncing, then globs keeps the source order" {
  write_rule many <<'RULE'
---
paths:
  - "z/**"
  - a.txt
  - m/*.md
---

Body.
RULE
  sync_run
  [ "$status" -eq 0 ]
  grep -Fxq 'globs: "z/**, a.txt, m/*.md"' "$REPO/.agents/rules/many.md"
}

@test "given a rule with no paths but a description, when syncing, then it is always_on with the description and no globs" {
  write_rule always <<'RULE'
---
description: Applies everywhere.
---

Be kind.
RULE
  sync_run
  [ "$status" -eq 0 ]
  printf -- '---\ntrigger: always_on\ndescription: "Applies everywhere."\n---\n\n%s\n\nBe kind.\n' "$(rule_marker always)" > "$BATS_TEST_TMPDIR/expected"
  run diff "$BATS_TEST_TMPDIR/expected" "$REPO/.agents/rules/always.md"
  [ "$status" -eq 0 ]
  run ! grep -q '^globs:' "$REPO/.agents/rules/always.md"
}

@test "given a rule with no paths and no description, when syncing, then the frontmatter is only trigger always_on" {
  write_rule bare <<'RULE'
---
---

Bare body.
RULE
  sync_run
  [ "$status" -eq 0 ]
  printf -- '---\ntrigger: always_on\n---\n\n%s\n\nBare body.\n' "$(rule_marker bare)" > "$BATS_TEST_TMPDIR/expected"
  run diff "$BATS_TEST_TMPDIR/expected" "$REPO/.agents/rules/bare.md"
  [ "$status" -eq 0 ]
}

@test "given a rule without any frontmatter, when syncing, then it is always_on and the whole file is the body" {
  write_rule plain <<'RULE'
# Plain

No frontmatter.
RULE
  sync_run
  [ "$status" -eq 0 ]
  grep -Fxq 'trigger: always_on' "$REPO/.agents/rules/plain.md"
  grep -Fxq 'No frontmatter.' "$REPO/.agents/rules/plain.md"
  grep -Fxq "$(rule_marker plain)" "$REPO/.agents/rules/plain.md"
}

@test "given a CRLF rule source, when syncing, then the generated rule has no carriage returns and the same content" {
  mkdir -p "$REPO/.claude/rules"
  printf -- '---\r\ndescription: Crlf rule.\r\npaths:\r\n  - "a/**"\r\n  - b.md\r\n---\r\n\r\n# Crlf\r\n' > "$REPO/.claude/rules/crlf.md"
  sync_run
  [ "$status" -eq 0 ]
  printf -- '---\ntrigger: glob\nglobs: "a/**, b.md"\ndescription: "Crlf rule."\n---\n\n%s\n\n# Crlf\n' "$(rule_marker crlf)" > "$BATS_TEST_TMPDIR/expected"
  run diff "$BATS_TEST_TMPDIR/expected" "$REPO/.agents/rules/crlf.md"
  [ "$status" -eq 0 ]
}

@test "given a rule body with a horizontal rule, when syncing, then the body is preserved verbatim" {
  write_rule hr <<'RULE'
---
paths:
  - "a/**"
---

Before.

---

After.
RULE
  sync_run
  [ "$status" -eq 0 ]
  printf -- '---\ntrigger: glob\nglobs: "a/**"\n---\n\n%s\n\nBefore.\n\n---\n\nAfter.\n' "$(rule_marker hr)" > "$BATS_TEST_TMPDIR/expected"
  run diff "$BATS_TEST_TMPDIR/expected" "$REPO/.agents/rules/hr.md"
  [ "$status" -eq 0 ]
}

@test "given a rule, when syncing twice, then the second run prints nothing" {
  write_bats_rule
  sync_run
  sync_run
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -z "$stderr" ]
}

@test "given a repo without .claude/rules, when syncing in every mode, then no .agents/rules folder is created and nothing fails" {
  sync_run
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/.agents/rules" ]
  sync_run --check
  [ "$status" -eq 0 ]
  sync_run --staged
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/.agents/rules" ]
}

@test "given a rule path containing a comma, when syncing, then it fails naming the file and writes nothing" {
  write_rule bad <<'RULE'
---
paths:
  - "a/{x,y}/**"
---

Body.
RULE
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/rules/bad.md"* ]]
  [ ! -e "$REPO/.agents/rules/bad.md" ]
  [ ! -e "$REPO/.agents/agents/alpha.md" ]
}

@test "given a rule path containing a double quote, when syncing, then it fails naming the file and writes nothing" {
  write_rule badq <<'RULE'
---
paths:
  - 'a"b/**'
---

Body.
RULE
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/rules/badq.md"* ]]
  [ ! -e "$REPO/.agents/rules/badq.md" ]
  [ ! -e "$REPO/.agents/agents/alpha.md" ]
}

@test "given a flow-list paths value, when syncing, then it fails naming the file and writes nothing" {
  write_rule flow <<'RULE'
---
paths: ["a/**", "b"]
---

Body.
RULE
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/rules/flow.md"* ]]
  [ ! -e "$REPO/.agents/rules/flow.md" ]
  [ ! -e "$REPO/.agents/agents/alpha.md" ]
}

@test "given a scalar paths value, when syncing, then it fails naming the file and writes nothing" {
  write_rule scalar <<'RULE'
---
paths: "a/**"
---

Body.
RULE
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/rules/scalar.md"* ]]
  [ ! -e "$REPO/.agents/rules/scalar.md" ]
  [ ! -e "$REPO/.agents/agents/alpha.md" ]
}

@test "given a paths key without items, when syncing, then it fails naming the file and writes nothing" {
  write_rule noitems <<'RULE'
---
paths:
description: x
---

Body.
RULE
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/rules/noitems.md"* ]]
  [ ! -e "$REPO/.agents/rules/noitems.md" ]
  [ ! -e "$REPO/.agents/agents/alpha.md" ]
}

@test "given a paths item with a trailing comment, when syncing, then it fails naming the file and writes nothing" {
  write_rule trail <<'RULE'
---
paths:
  - "a/**" # note
---

Body.
RULE
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/rules/trail.md"* ]]
  [ ! -e "$REPO/.agents/rules/trail.md" ]
  [ ! -e "$REPO/.agents/agents/alpha.md" ]
}

@test "given a single-quoted paths item, when syncing, then it fails naming the file and writes nothing" {
  write_rule sq <<'RULE'
---
paths:
  - 'a/**'
---

Body.
RULE
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/rules/sq.md"* ]]
  [ ! -e "$REPO/.agents/rules/sq.md" ]
  [ ! -e "$REPO/.agents/agents/alpha.md" ]
}

@test "given a block-scalar description, when syncing, then it fails naming the file and writes nothing" {
  write_rule blockdesc <<'RULE'
---
description: >-
  folded text
paths:
  - "a/**"
---

Body.
RULE
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/rules/blockdesc.md"* ]]
  [ ! -e "$REPO/.agents/rules/blockdesc.md" ]
  [ ! -e "$REPO/.agents/agents/alpha.md" ]
}

@test "given an unclosed frontmatter, when syncing, then it fails naming the file and writes nothing" {
  write_rule unclosed <<'RULE'
---
paths:
  - "a/**"

Body.
RULE
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/rules/unclosed.md"* ]]
  [ ! -e "$REPO/.agents/rules/unclosed.md" ]
  [ ! -e "$REPO/.agents/agents/alpha.md" ]
}

@test "given an empty paths item, when syncing, then it fails naming the file and writes nothing" {
  write_rule emptyitem <<'RULE'
---
paths:
  - "a/**"
  -
---

Body.
RULE
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/rules/emptyitem.md"* ]]
  [ ! -e "$REPO/.agents/rules/emptyitem.md" ]
  [ ! -e "$REPO/.agents/agents/alpha.md" ]
}

@test "given an empty description value, when syncing, then it fails naming the file and writes nothing" {
  write_rule emptydesc <<'RULE'
---
description:
  continued on the next line
paths:
  - "a/**"
---

Body.
RULE
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/rules/emptydesc.md"* ]]
  [ ! -e "$REPO/.agents/rules/emptydesc.md" ]
  [ ! -e "$REPO/.agents/agents/alpha.md" ]
}

@test "given a rule file in a subfolder of .claude/rules, when syncing, then it fails naming the file and writes nothing" {
  mkdir -p "$REPO/.claude/rules/sub"
  printf 'Body.\n' > "$REPO/.claude/rules/sub/nested.md"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/rules/sub/nested.md"* ]]
  [ ! -e "$REPO/.agents/rules" ]
  [ ! -e "$REPO/.agents/agents/alpha.md" ]
}

@test "given a comment-only line inside the paths list, when syncing, then the rule is accepted" {
  write_rule cmt <<'RULE'
---
paths:
  # why these
  - "a/**"
# column zero comment
  - b.md
---

Body.
RULE
  sync_run
  [ "$status" -eq 0 ]
  grep -Fxq 'globs: "a/**, b.md"' "$REPO/.agents/rules/cmt.md"
}

@test "given a rule path containing a comma, when running --check or --staged, then both fail naming the file" {
  write_rule bad <<'RULE'
---
paths:
  - "a,b"
---

Body.
RULE
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/rules/bad.md"* ]]
  g add -A
  sync_run --staged
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".claude/rules/bad.md"* ]]
  [ ! -e "$REPO/.agents/rules/bad.md" ]
}

@test "given a valid rule and an invalid one, when syncing, then the valid one is not written either" {
  write_bats_rule
  write_rule bad <<'RULE'
---
paths:
  - "a,b"
---

Body.
RULE
  sync_run
  [ "$status" -eq 1 ]
  [ ! -e "$REPO/.agents/rules/bats.md" ]
}

@test "given rules in sync, when running --check, then it exits 0 silently" {
  write_bats_rule
  sync_run
  sync_run --check
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -z "$stderr" ]
}

@test "given a rule with no generated copy, when running --check, then it exits 1 saying it is out of date and writes nothing" {
  write_bats_rule
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/rules/bats.md is out of date"* ]]
  [ ! -e "$REPO/.agents/rules/bats.md" ]
}

@test "given an edited rule source, when running --check, then the generated rule is reported out of date" {
  write_bats_rule
  sync_run
  g add -A && g commit -q -m gen
  sed 's/^description: .*/description: Changed./' "$REPO/.claude/rules/bats.md" > "$BATS_TEST_TMPDIR/r.new"
  mv "$BATS_TEST_TMPDIR/r.new" "$REPO/.claude/rules/bats.md"
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/rules/bats.md is out of date"* ]]
}

@test "given an out-of-date rule that was not hand edited, when syncing, then it is rewritten" {
  write_bats_rule
  sync_run
  g add -A && g commit -q -m gen
  sed 's/^description: .*/description: Changed./' "$REPO/.claude/rules/bats.md" > "$BATS_TEST_TMPDIR/r.new"
  mv "$BATS_TEST_TMPDIR/r.new" "$REPO/.claude/rules/bats.md"
  sync_run
  [ "$status" -eq 0 ]
  [[ "$output" == *"Updated .agents/rules/bats.md"* ]]
  grep -Fxq 'description: "Changed."' "$REPO/.agents/rules/bats.md"
}

@test "given a hand-edited generated rule, when running --check, then it is reported out of date" {
  write_bats_rule
  sync_run
  g add -A && g commit -q -m gen
  echo "hand edit" >> "$REPO/.agents/rules/bats.md"
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/rules/bats.md is out of date"* ]]
}

@test "given an unstaged hand edit to a generated rule, when syncing, then it refuses naming the source and a git checkout hint and keeps the edit" {
  write_bats_rule
  sync_run
  g add -A && g commit -q -m gen
  echo "hand edit" >> "$REPO/.agents/rules/bats.md"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/rules/bats.md is generated from .claude/rules/bats.md and was edited by hand."* ]]
  [[ "$stderr" == *"git checkout HEAD -- .agents/rules/bats.md"* ]]
  grep -Fxq 'hand edit' "$REPO/.agents/rules/bats.md"
}

@test "given a staged hand edit to a generated rule, when syncing with --staged, then it refuses with exit 1" {
  write_bats_rule
  g add .claude/rules/bats.md
  sync_run --staged
  g commit -q -m gen
  echo "hand edit" >> "$REPO/.agents/rules/bats.md"
  g add .agents/rules/bats.md
  sync_run --staged
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/rules/bats.md is generated from .claude/rules/bats.md and was edited by hand."* ]]
}

@test "given a staged rule source, when syncing with --staged, then the generated rule is written and staged from the index" {
  write_bats_rule
  g add .claude/rules/bats.md
  printf 'unstaged\n' >> "$REPO/.claude/rules/bats.md"
  sync_run --staged
  [ "$status" -eq 0 ]
  run g ls-files .agents/rules/bats.md
  [ "$output" = ".agents/rules/bats.md" ]
  run g show :.agents/rules/bats.md
  [[ "$output" == *"Use run !."* ]]
  [[ "$output" != *"unstaged"* ]]
}

@test "given an untracked rule source, when syncing with --staged, then it is ignored" {
  write_bats_rule
  sync_run --staged
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/.agents/rules/bats.md" ]
}

@test "given a generated rule whose source was deleted, when syncing, then the rule is removed" {
  write_bats_rule
  sync_run
  g add -A && g commit -q -m gen
  rm "$REPO/.claude/rules/bats.md"
  sync_run
  [ "$status" -eq 0 ]
  [[ "$output" == *"Removed .agents/rules/bats.md"* ]]
  [ ! -e "$REPO/.agents/rules/bats.md" ]
}

@test "given a generated rule whose source was removed, when running --check, then it exits 1 saying it is stale and keeps the file" {
  write_bats_rule
  sync_run
  g add -A && g commit -q -m gen
  rm "$REPO/.claude/rules/bats.md"
  sync_run --check
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/rules/bats.md is stale"* ]]
  [ -e "$REPO/.agents/rules/bats.md" ]
}

@test "given a staged rule removal, when syncing with --staged, then the generated rule leaves the index" {
  write_bats_rule
  g add -A
  sync_run --staged
  g commit -q -m gen
  g rm -q .claude/rules/bats.md
  sync_run --staged
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/.agents/rules/bats.md" ]
  run g ls-files .agents/rules
  [ -z "$output" ]
}

@test "given a stale generated rule with hand edits, when syncing, then it refuses and says its source was removed" {
  write_bats_rule
  sync_run
  g add -A && g commit -q -m gen
  rm "$REPO/.claude/rules/bats.md"
  echo "hand edit" >> "$REPO/.agents/rules/bats.md"
  sync_run
  [ "$status" -eq 1 ]
  [[ "$stderr" == *".agents/rules/bats.md was generated from .claude/rules/bats.md, which was removed, and has hand edits."* ]]
  [ -e "$REPO/.agents/rules/bats.md" ]
}

@test "given a hand-written rule without the marker, when syncing in every mode, then it is left alone" {
  sync_run
  mkdir -p "$REPO/.agents/rules"
  printf -- '---\ntrigger: always_on\n---\n\nMine.\n' > "$REPO/.agents/rules/mine.md"
  sync_run
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  sync_run --check
  [ "$status" -eq 0 ]
  sync_run --staged
  [ "$status" -eq 0 ]
  [ -e "$REPO/.agents/rules/mine.md" ]
}
