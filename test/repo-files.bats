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

@test "given AGENTS.md, when reading the generated-files rule, then it lists the Antigravity and Copilot agent folders only" {
  rule=$(grep -m1 '^- Never edit generated files' "$REAL_ROOT/AGENTS.md")
  [ -n "$rule" ]
  list=${rule%%. *}
  [[ "$list" != *"CLAUDE.md"* ]]
  [[ "$list" != *"GEMINI.md"* ]]
  [[ "$list" != *".gemini"* ]]
  [[ "$list" == *".agents/agents/"* ]]
  [[ "$list" == *".github/agents/"* ]]
}

@test "given the repo, when looking for Gemini leftovers, then GEMINI.md and .gemini are gone" {
  [ ! -e "$REAL_ROOT/GEMINI.md" ]
  [ ! -e "$REAL_ROOT/.gemini" ]
}

@test "given the repo, when reading .agents/hooks.json, then it is valid JSON with a SessionStart command running install-hooks.sh" {
  f="$REAL_ROOT/.agents/hooks.json"
  [ -f "$f" ]
  python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$f"
  python3 - "$f" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
cmds = [h.get("command", "") for g in d.values() for h in g.get("SessionStart", []) if h.get("type") == "command"]
assert any("scripts/install-hooks.sh" in c for c in cmds), cmds
PY
}

@test "given every Claude agent source, when reading model lines, then none has gemini-model and any antigravity-model is valid" {
  shopt -s nullglob
  files=("$REAL_ROOT"/.claude/agents/*.md)
  [ "${#files[@]}" -gt 0 ]
  for f in "${files[@]}"; do
    run ! grep -q '^gemini-model:' "$f"
    grep -Eq '^antigravity-model:[[:space:]]*(inherit|flash|pro)[[:space:]]*$' "$f" || { echo "missing or invalid antigravity-model: $f" >&2; return 1; }
    [ "$(grep -c '^antigravity-model:' "$f")" -eq 1 ]
  done
}

# README.md split on the "## Upgrading from an older copy" heading.
readme_section() { # prints only that section
  awk '/^## /{in_s = ($0 == "## Upgrading from an older copy")} in_s' "$REAL_ROOT/README.md"
}
readme_outside() { # prints everything except that section
  awk '/^## /{in_s = ($0 == "## Upgrading from an older copy")} !in_s' "$REAL_ROOT/README.md"
}

@test "given AGENTS.md, when searching for Gemini references, then there are none" {
  run ! grep -Eq 'Gemini CLI|GEMINI\.md|\.gemini/' "$REAL_ROOT/AGENTS.md"
}

@test "given README.md, when searching outside the upgrade section, then there are no Gemini references" {
  out=$(readme_outside)
  [ -n "$out" ]
  [[ "$out" != *"Gemini CLI"* ]]
  [[ "$out" != *"GEMINI.md"* ]]
  [[ "$out" != *".gemini/"* ]]
}

@test "given README.md, when reading the upgrade section, then it exists and names GEMINI.md and .gemini/" {
  sec=$(readme_section)
  [ -n "$sec" ]
  [[ "$sec" == *"GEMINI.md"* ]]
  [[ "$sec" == *".gemini/"* ]]
}

@test "given AGENTS.md, when reading the Agents section, then it names Antigravity CLI and antigravity-model" {
  grep -q 'Antigravity CLI' "$REAL_ROOT/AGENTS.md"
  grep -q 'antigravity-model' "$REAL_ROOT/AGENTS.md"
}

@test "given AGENTS.md, when reading it, then it says CLAUDE.md only imports AGENTS.md" {
  grep -q 'CLAUDE.md' "$REAL_ROOT/AGENTS.md"
  grep -Eqi 'CLAUDE\.md.*import' "$REAL_ROOT/AGENTS.md"
}

@test "given README.md, when searching for CLAUDE.md wording, then it never says one-line" {
  run ! grep -qi 'one-line' "$REAL_ROOT/README.md"
}

@test "given the reviewer source, when reading it, then it declares codex-sandbox read-only and the generated TOML matches" {
  grep -qx 'codex-sandbox: read-only' "$REAL_ROOT/.claude/agents/reviewer.md"
  grep -qx 'sandbox_mode = "read-only"' "$REAL_ROOT/.codex/agents/reviewer.toml"
}

@test "given AGENTS.md, when reading the generated-files rule, then it also lists .codex/agents/" {
  rule=$(grep -m1 '^- Never edit generated files' "$REAL_ROOT/AGENTS.md")
  list=${rule%%. *}
  [[ "$list" == *".codex/agents/"* ]]
}

@test "given AGENTS.md, when reading the Agents section, then it names Codex, codex-model and codex-sandbox" {
  grep -q 'Codex' "$REAL_ROOT/AGENTS.md"
  grep -q 'codex-sandbox' "$REAL_ROOT/AGENTS.md"
  grep -q 'codex-model' "$REAL_ROOT/AGENTS.md"
}

@test "given every Claude agent source, when looking for generated Codex files, then each has a valid TOML with name, description and instructions" {
  shopt -s nullglob
  sources=("$REAL_ROOT"/.claude/agents/*.md)
  [ "${#sources[@]}" -gt 0 ]
  for src in "${sources[@]}"; do
    n=$(basename "$src" .md)
    f="$REAL_ROOT/.codex/agents/$n.toml"
    [ -f "$f" ] || { echo "missing $f" >&2; return 1; }
    python3 - "$f" "$n" <<'PY'
import sys, tomllib
d = tomllib.load(open(sys.argv[1], "rb"))
assert d["name"] == sys.argv[2], d["name"]
assert d["description"].strip()
assert d["developer_instructions"].strip()
PY
  done
}

# --- disallowedTools --------------------------------------------------------

@test "given the reviewer source, when reading it, then it disallows Write, Edit and NotebookEdit" {
  grep -Fxq 'disallowedTools: Write, Edit, NotebookEdit' "$REAL_ROOT/.claude/agents/reviewer.md"
}

@test "given the generated Antigravity reviewer, when reading its tools, then they are exactly run_command, read_file and search_web" {
  tools=$(sed -n '/^tools:/,/^---$/p' "$REAL_ROOT/.agents/agents/reviewer.md" | sed '1d;$d' | sed 's/^  - //')
  [ "$tools" = "$(printf 'run_command\nread_file\nsearch_web')" ]
}

@test "given the generated Copilot reviewer, when reading its tools line, then it is the full alias list without edit" {
  grep -Fxq 'tools: ["execute", "read", "search", "agent", "web", "todo", "github/*"]' "$REAL_ROOT/.github/agents/reviewer.agent.md"
}

@test "given README.md, when reading the Customization section, then it mentions disallowedTools" {
  sec=$(awk '/^## /{in_s = ($0 == "## Customization")} in_s' "$REAL_ROOT/README.md")
  [ -n "$sec" ]
  [[ "$sec" == *"disallowedTools"* ]]
}
