#!/usr/bin/env bats
# Repo rules for top-level instruction files. Reads the real repo read-only.

load test_helper

@test "given the repo, when reading CLAUDE.md, then it only imports AGENTS.md besides comments" {
  [ -f "$REAL_ROOT/CLAUDE.md" ]
  grep -qx '@AGENTS.md' "$REAL_ROOT/CLAUDE.md"
  other=$(grep -v '^[[:space:]]*$' "$REAL_ROOT/CLAUDE.md" | grep -v '^<!--.*-->[[:space:]]*$' | grep -vx '@AGENTS.md' || true)
  [ -z "$other" ]
}

@test "given CLAUDE.md, when reading it, then it is not marked as generated" {
  run ! grep -q 'Generated from AGENTS.md' "$REAL_ROOT/CLAUDE.md"
}

@test "given AGENTS.md, when reading the generated-files rule, then CLAUDE.md is not listed as generated but GEMINI.md is" {
  rule=$(grep -m1 '^- Never edit generated files' "$REAL_ROOT/AGENTS.md")
  [ -n "$rule" ]
  list=${rule%%. *}
  [[ "$list" != *"CLAUDE.md"* ]]
  [[ "$list" == *"GEMINI.md"* ]]
}

@test "given AGENTS.md, when reading it, then it says CLAUDE.md only imports AGENTS.md" {
  grep -q 'CLAUDE.md' "$REAL_ROOT/AGENTS.md"
  grep -Eqi 'CLAUDE\.md.*import' "$REAL_ROOT/AGENTS.md"
}
