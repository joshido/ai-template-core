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


# --- shared Claude Code settings --------------------------------------------

# Run a python snippet against .claude/settings.json (parsed as `d`).
settings_py() { # $1 = python code
  python3 -c 'import json, sys
d = json.load(open(sys.argv[1]))
exec(sys.argv[2])' "$REAL_ROOT/.claude/settings.json" "$@"
}

@test "given .claude/settings.json, when parsing it, then it is valid JSON and keeps the SessionStart hook running install-hooks.sh" {
  settings_py 'cmds = [h.get("command", "") for g in d["hooks"]["SessionStart"] for h in g["hooks"] if h.get("type") == "command"]
assert "\"$CLAUDE_PROJECT_DIR\"/scripts/install-hooks.sh" in cmds, cmds'
}

@test "given .claude/settings.json, when reading enabledPlugins, then it enables only the GitHub plugin" {
  settings_py 'assert d["enabledPlugins"] == {"github@claude-plugins-official": True}, d.get("enabledPlugins")'
}

@test "given .claude/settings.json, when reading it, then it adds no extra marketplaces" {
  settings_py 'assert "extraKnownMarketplaces" not in d, d.get("extraKnownMarketplaces")'
}

@test "given .claude/settings.json, when reading permissions.deny, then it blocks edits to generated agent folders and the cd command" {
  settings_py 'deny = d["permissions"]["deny"]
for r in ["Edit(/.agents/agents/**)", "Edit(/.codex/agents/**)", "Edit(/.github/agents/**)", "Bash(cd)", "Bash(cd *)"]:
    assert r in deny, (r, deny)'
}

@test "given every folder holding generated agent files, when reading permissions.deny, then each has an Edit deny rule" {
  shopt -s nullglob dotglob
  found=0
  for dir in "$REAL_ROOT"/.*/agents; do
    rel=${dir#"$REAL_ROOT"/}
    [ "$rel" = ".claude/agents" ] && continue
    generated=0
    for f in "$dir"/*; do
      [ -f "$f" ] && grep -Eq '^(<!--|#) Generated from .* by scripts/sync-agent-files\.sh' "$f" && generated=1
    done
    [ $generated = 1 ] || continue
    found=$((found + 1))
    settings_py 'import sys
rule = "Edit(/" + sys.argv[3] + "/**)"
assert rule in d["permissions"]["deny"], rule' "$rel" 2>&1 || { echo "no deny rule for $rel" >&2; return 1; }
  done
  [ "$found" -ge 3 ]
}

@test "given .claude/settings.json, when reading permissions.allow, then it has the tool rules, no blanket grants and no git rules" {
  settings_py 'allow = d["permissions"]["allow"]
for r in ["Bash(bats *)", "Bash(shellcheck *)", "Bash(zizmor *)", "Bash(scripts/check.sh)"]:
    assert r in allow, (r, allow)
for r in ["Bash", "Bash(*)", "Edit", "Write"]:
    assert r not in allow, (r, allow)
assert not [r for r in allow if r.startswith("Bash(git")], allow'
}

@test "given README.md, when reading the What's Included table, then the settings.json row mentions the plugin and permissions" {
  row=$(grep -m1 '^| `.claude/settings.json`' "$REAL_ROOT/README.md")
  [ -n "$row" ]
  [[ "$row" == *"plugin"* ]]
  [[ "$row" == *"permissions"* ]]
}

# --- shared skills ----------------------------------------------------------

@test "given .agents/skills, when listing it, then it has exactly write-plan, commit-and-pr and fixup-commits" {
  [ -d "$REAL_ROOT/.agents/skills" ]
  [ "$(ls "$REAL_ROOT/.agents/skills" | sort | tr '\n' ' ')" = "commit-and-pr fixup-commits write-plan " ]
}

@test "given each shared skill, when reading its SKILL.md, then name matches the folder, description is set and the Claude copy is generated" {
  for n in write-plan commit-and-pr fixup-commits; do
    f="$REAL_ROOT/.agents/skills/$n/SKILL.md"
    [ -f "$f" ] || { echo "missing $f" >&2; return 1; }
    fm=$(awk '/^---[ \t]*$/{if (++c == 2) exit; next} c == 1' "$f")
    printf '%s\n' "$fm" | grep -qx "name: $n" || { echo "bad name in $f" >&2; return 1; }
    desc=$(printf '%s\n' "$fm" | sed -n 's/^description:[[:space:]]*//p')
    [ -n "$desc" ] || { echo "empty description in $f" >&2; return 1; }
    g="$REAL_ROOT/.claude/skills/$n/SKILL.md"
    [ -f "$g" ] || { echo "missing $g" >&2; return 1; }
    grep -Fxq "<!-- Generated from .agents/skills/$n/SKILL.md by scripts/sync-agent-files.sh. Edit that file instead. -->" "$g"
  done
}

@test "given the repo, when looking for the plan template, then .ai/plan-template.md is gone and write-plan holds the plan format" {
  [ ! -e "$REAL_ROOT/.ai/plan-template.md" ]
  f="$REAL_ROOT/.agents/skills/write-plan/SKILL.md"
  [ -f "$f" ]
  grep -Fq '## Plan:' "$f"
  grep -Fq '**Out of scope:**' "$f"
}

@test "given AGENTS.md, when reading it, then it names the three skills, not plan-template, and the generated-files rule lists .claude/skills/" {
  for n in write-plan commit-and-pr fixup-commits; do
    grep -q "$n" "$REAL_ROOT/AGENTS.md" || { echo "AGENTS.md missing $n" >&2; return 1; }
  done
  run ! grep -q 'plan-template' "$REAL_ROOT/AGENTS.md"
  rule=$(grep -m1 '^- Never edit generated files' "$REAL_ROOT/AGENTS.md")
  [ -n "$rule" ]
  [[ "$rule" == *".claude/skills/"* ]]
}

@test "given the git rebase autosquash command, when searching, then it lives in fixup-commits and not in AGENTS.md" {
  grep -Fq 'GIT_SEQUENCE_EDITOR' "$REAL_ROOT/.agents/skills/fixup-commits/SKILL.md"
  run ! grep -q 'GIT_SEQUENCE_EDITOR' "$REAL_ROOT/AGENTS.md"
}

@test "given README.md, when reading it, then it does not mention plan-template and lists the skill folders in What's Included" {
  run ! grep -q 'plan-template' "$REAL_ROOT/README.md"
  grep -q '^| `.agents/skills/`' "$REAL_ROOT/README.md"
  grep -q '^| `.claude/skills/`' "$REAL_ROOT/README.md"
}

# --- task tracks (Full / Light) ----------------------------------------------

@test "given AGENTS.md, when reading the Workflow, then it defines a Full track and a Light track and the Full track names Tester, Developer and Reviewer" {
  grep -q '^- \*\*Full\*\* track:' "$REAL_ROOT/AGENTS.md"
  grep -q '^- \*\*Light\*\* track:' "$REAL_ROOT/AGENTS.md"
  line=$(grep -iE '(\*\*full\*\*|full track|track.*full)' "$REAL_ROOT/AGENTS.md" | grep -i 'tester' | grep -i 'developer' | grep -i 'reviewer' | head -n 1)
  [ -n "$line" ]
}

@test "given AGENTS.md, when reading the Full track line, then it lists code or scripts, hooks, CI and permission or security settings" {
  line=$(grep -i 'full' "$REAL_ROOT/AGENTS.md" | grep -i 'track' | grep -i 'hook' | head -n 1)
  [ -n "$line" ]
  [[ "${line,,}" == *"code"* || "${line,,}" == *"script"* ]]
  [[ "${line,,}" == *"hooks"* ]]
  [[ "$line" == *"CI"* ]]
  [[ "${line,,}" == *"permission"* || "${line,,}" == *"security"* ]]
}

@test "given AGENTS.md, when reading the Light track line, then it has no Tester and no per-task review" {
  line=$(grep -i 'light' "$REAL_ROOT/AGENTS.md" | grep -i 'track' | grep -i 'no tester' | head -n 1)
  [ -n "$line" ]
  [[ "${line,,}" == *"per-task review"* ]]
}

@test "given AGENTS.md, when reading the Workflow, then a branch review of the whole diff comes before the PR step and a single Full task is exempt" {
  review_ln=$(grep -n -E '^[0-9]+\. \*\*Branch review' "$REAL_ROOT/AGENTS.md" | head -n 1 | cut -d: -f1)
  pr_ln=$(grep -n '\*\*PR\.\*\*' "$REAL_ROOT/AGENTS.md" | head -n 1 | cut -d: -f1)
  [ -n "$review_ln" ]
  [ -n "$pr_ln" ]
  [ "$review_ln" -lt "$pr_ln" ]
  line=$(sed -n "${review_ln}p" "$REAL_ROOT/AGENTS.md")
  [[ "${line,,}" == *"reviewer"* ]]
  [[ "${line,,}" == *"whole"* ]]
  [[ "${line,,}" == *"single full"* ]]
}

@test "given AGENTS.md, when reading the Light track, then a Light change that breaks a pinning test is fixed by the Orchestrator in the same task" {
  line=$(grep -i 'light' "$REAL_ROOT/AGENTS.md" | grep -i 'test' | grep -i 'same task' | head -n 1)
  [ -n "$line" ]
  [[ "${line,,}" == *"orchestrator"* ]]
}

@test "given AGENTS.md, when reading the rules, then Never skip a step is scoped to the task's track" {
  line=$(grep -m1 'Never skip a step' "$REAL_ROOT/AGENTS.md")
  [ -n "$line" ]
  [[ "${line,,}" == *"track"* ]]
}

@test "given the write-plan skill, when reading the task table, then it has a Track column and explains Full and Light" {
  f="$REAL_ROOT/.agents/skills/write-plan/SKILL.md"
  hdr=$(grep -m1 -E '^\| *#' "$f")
  [ -n "$hdr" ]
  [[ "$hdr" == *"Track"* ]]
  grep -q 'Full' "$f"
  grep -q 'Light' "$f"
}

@test "given the commit-and-pr skill, when reading it, then it requires the branch review before opening the PR and ties the review check to the track" {
  f="$REAL_ROOT/.agents/skills/commit-and-pr/SKILL.md"
  grep -qi 'branch review' "$f"
  grep -qi 'track' "$f"
}

@test "given the reviewer agent, when reading its description, then it covers a task or the whole branch" {
  line=$(grep -m1 '^description:' "$REAL_ROOT/.claude/agents/reviewer.md")
  [ -n "$line" ]
  [[ "${line,,}" == *"branch"* ]]
  [[ "${line,,}" == *"task"* ]]
}

@test "given README.md, when reading Workflow Overview, then it shows the Full and Light tracks and a branch review" {
  section=$(awk '/^## /{in_s = ($0 == "## Workflow Overview"); next} in_s' "$REAL_ROOT/README.md")
  [ -n "$section" ]
  [[ "$section" == *"Full"* ]]
  [[ "$section" == *"Light"* ]]
  [[ "${section,,}" == *"branch review"* ]]
}

@test "given the real repo, when running sync-agent-files.sh --check, then the generated skills and agents are in sync" {
  run bash "$REAL_ROOT/scripts/sync-agent-files.sh" --check
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "given AGENTS.md, when a task mixes tracks or the track is unclear, then it is Full" {
  grep -qi 'touches anything on the Full list is Full' "$REAL_ROOT/AGENTS.md"
  grep -qi 'when unsure, choose Full' "$REAL_ROOT/AGENTS.md"
  grep -qi 'when unsure, choose Full' "$REAL_ROOT/.agents/skills/write-plan/SKILL.md"
}

@test "given AGENTS.md, when the branch review has findings, then it is re-run and the PR waits for it" {
  line=$(grep -E '^[0-9]+\. \*\*Branch review' "$REAL_ROOT/AGENTS.md")
  [[ "$line" == *"re-run the review"* ]]
  [[ "$line" == *"Never open the PR with open branch-review findings"* ]]
}

@test "given the developer agent, when it gets a Light task, then it makes only the described edit and keeps the tests passing" {
  grep -q '^description:.*Light task' "$REAL_ROOT/.claude/agents/developer.md"
  grep -q '^- On a Light task (no Tester tests): make only the edit described and keep the existing tests passing\.$' "$REAL_ROOT/.claude/agents/developer.md"
}

# --- handoffs and the Tool Caller

@test "given AGENTS.md, when reading the handoff rule, then handoffs give file paths, the diff and the commands, never pasted file contents" {
  line=$(grep -m1 '^- Every handoff' "$REAL_ROOT/AGENTS.md")
  [ -n "$line" ]
  [[ "$line" == *"stack and exact commands"* ]]
  [[ "$line" == *"file paths"* ]]
  [[ "$line" == *"the diff"* ]]
  [[ "$line" == *"never pasted file contents"* ]]
}

@test "given AGENTS.md, when reading the Tool Caller bullet, then it is for wide searches and doc lookups, not test, lint or scan runs" {
  line=$(grep -m1 '^- .*Tool Caller' "$REAL_ROOT/AGENTS.md")
  [ -n "$line" ]
  [[ "$line" == *"wide searches"* ]]
  [[ "$line" == *"doc lookups"* ]]
  [[ "$line" != *"test/lint/scan runs"* ]]
  [[ "$line" != *"high-output"* ]]
}

@test "given AGENTS.md, when reading the Tool Caller bullet, then test, lint and scan commands run yourself printing only failures, and single reads and greps stay yourself" {
  line=$(grep -m1 '^- .*Tool Caller' "$REAL_ROOT/AGENTS.md")
  [ -n "$line" ]
  [[ "$line" == *"run test, lint and scan commands yourself"* ]]
  [[ "$line" == *"only the failures"* ]]
  [[ "$line" == *"grep"* ]]
  [[ "$line" == *"tail"* ]]
  [[ "$line" == *"single file reads and greps yourself"* ]]
}

@test "given the AGENTS.md agents table, when reading the tool-caller row, then its Job is wide searches and doc lookups, not test or lint runs" {
  row=$(grep -m1 '^| `tool-caller`' "$REAL_ROOT/AGENTS.md")
  [ -n "$row" ]
  job=$(printf '%s\n' "$row" | awk -F'|' '{print $4}')
  [ -n "$job" ]
  [[ "${job,,}" == *"search"* ]]
  [[ "${job,,}" == *"doc lookups"* ]]
  [[ "${job,,}" != *"test"* ]]
  [[ "${job,,}" != *"lint"* ]]
  [[ "${job,,}" != *"high-output"* ]]
}

@test "given the tool-caller agent, when reading its description, then it covers searches and doc lookups but not test, lint or security runs" {
  line=$(grep -m1 '^description:' "$REAL_ROOT/.claude/agents/tool-caller.md")
  [ -n "$line" ]
  [[ "${line,,}" == *"search"* ]]
  [[ "${line,,}" == *"doc lookups"* ]]
  [[ "${line,,}" != *"test"* ]]
  [[ "${line,,}" != *"lint"* ]]
  [[ "${line,,}" != *"security runs"* ]]
}

@test "given the tool-caller agent, when reading its body, then running tests is not its job but searches still are" {
  body=$(awk 'fm >= 2 {print; next} /^---[[:space:]]*$/ {fm++}' "$REAL_ROOT/.claude/agents/tool-caller.md")
  [ -n "$body" ]
  [[ "$body" == *"# Tool Caller"* ]]
  [[ "$body" == *"Searches:"* ]]
  [[ "${body,,}" != *"pass/fail"* ]]
  [[ "${body,,}" != *"test, lint"* ]]
  [[ "${body,,}" != *"test run"* ]]
}

@test "given the generated tool-caller copies, when reading each description, then none mentions test, lint or security runs and each mentions search" {
  for pair in \
    ".agents/agents/tool-caller.md|^description:" \
    ".github/agents/tool-caller.agent.md|^description:" \
    ".codex/agents/tool-caller.toml|^description = "; do
    f="$REAL_ROOT/${pair%%|*}"
    line=$(grep -m1 -E "${pair#*|}" "$f")
    [ -n "$line" ]
    [[ "${line,,}" == *"search"* ]]
    [[ "${line,,}" != *"test, lint"* ]]
    [[ "${line,,}" != *"security runs"* ]]
  done
}

# --- hard rules as checks ---------------------------------------------------

@test "given .claude/settings.json, when reading hooks.Stop, then it runs stop-check.sh and SessionStart is kept" {
  settings_py 'cmds = [h.get("command", "") for g in d["hooks"]["Stop"] for h in g["hooks"] if h.get("type") == "command"]
assert cmds == ["\"$CLAUDE_PROJECT_DIR\"/scripts/stop-check.sh"], cmds
start = [h.get("command", "") for g in d["hooks"]["SessionStart"] for h in g["hooks"]]
assert "\"$CLAUDE_PROJECT_DIR\"/scripts/install-hooks.sh" in start, start'
}

@test "given AGENTS.md, when reading the Branches and Commits rules, then the pre-push hook refusing main replaces the prose rule" {
  grep -Fxq -- '- The pre-push hook refuses pushes to `main`; open a PR instead.' "$REAL_ROOT/AGENTS.md"
  run ! grep -Fq 'Never push directly to `main`' "$REAL_ROOT/AGENTS.md"
}

@test "given README.md, when reading the What's Included table, then it has rows for scripts/check.sh and scripts/stop-check.sh" {
  row=$(grep -m1 '^| `scripts/check.sh` |' "$REAL_ROOT/README.md")
  [ -n "$row" ]
  [[ "$row" == *"shellcheck"* ]]
  [[ "$row" == *"bats"* ]]
  row=$(grep -m1 '^| `scripts/stop-check.sh` |' "$REAL_ROOT/README.md")
  [ -n "$row" ]
  [[ "$row" == *"Stop"* ]]
  [[ "$row" == *"CHECK_ON_STOP"* ]]
}

@test "given README.md, when reading the pre-push row, then it says it blocks pushes to main" {
  row=$(grep -m1 '^| `.githooks/pre-push` |' "$REAL_ROOT/README.md")
  [ -n "$row" ]
  [[ "$row" == *"main"* ]]
  [[ "$row" == *"fixup"* ]]
}

@test "given README.md, when looking for the opt-in, then a line says to set CHECK_ON_STOP=1 under env in .claude/settings.local.json" {
  line=$(grep 'CHECK_ON_STOP=1' "$REAL_ROOT/README.md" | grep 'settings.local.json' | grep -m1 '"env"' || true)
  [ -n "$line" ]
}
