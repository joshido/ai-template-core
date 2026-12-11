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
  rule=$(grep -m1 '^- Generated files:' "$REAL_ROOT/AGENTS.md")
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
  rule=$(grep -m1 '^- Generated files:' "$REAL_ROOT/AGENTS.md")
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

@test "given .agents/skills, when listing it, then it has exactly feature-workflow, write-plan, commit-and-pr and fixup-commits" {
  [ -d "$REAL_ROOT/.agents/skills" ]
  [ "$(ls "$REAL_ROOT/.agents/skills" | sort | tr '\n' ' ')" = "commit-and-pr feature-workflow fixup-commits write-plan " ]
}

@test "given each shared skill, when reading its SKILL.md, then name matches the folder, description is set and the Claude copy is generated" {
  for n in feature-workflow write-plan commit-and-pr fixup-commits; do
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

@test "given AGENTS.md, when reading it, then it names the four skills, not plan-template, and the generated-files rule lists .claude/skills/" {
  for n in feature-workflow write-plan commit-and-pr fixup-commits; do
    grep -q "$n" "$REAL_ROOT/AGENTS.md" || { echo "AGENTS.md missing $n" >&2; return 1; }
  done
  run ! grep -q 'plan-template' "$REAL_ROOT/AGENTS.md"
  rule=$(grep -m1 '^- Generated files:' "$REAL_ROOT/AGENTS.md")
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

# Optional delegation and one completion check: Full = tests first then
# implementation, Light = direct edit, no per-task review, one branch review.

# Print the numbered workflow step N (full line) from the feature-workflow skill.
step_line() {
  grep -m1 -E "^$1\. \*\*" "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md"
}

@test "given the feature-workflow skill, when reading the Workflow tracks, then Full is behaviour changes with tests first then the implementation" {
  line=$(grep -m1 '^- \*\*Full\*\* track:' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md")
  [ -n "$line" ]
  [[ "${line,,}" == *"behaviour changes"* ]]
  [[ "${line,,}" == *"code"* ]]
  [[ "${line,,}" == *"scripts"* ]]
  [[ "${line,,}" == *"hooks"* ]]
  [[ "$line" == *"CI"* ]]
  [[ "${line,,}" == *"permission"* ]]
  [[ "${line,,}" == *"security"* ]]
  [[ "${line,,}" == *"tests first"* ]]
  [[ "${line,,}" == *"implementation"* ]]
  [[ "$line" != *"Tester → Developer → Reviewer"* ]]
}

@test "given the feature-workflow skill, when reading the Light track line, then it is a direct edit with no tests written and the Orchestrator updates pinning tests" {
  line=$(grep -m1 '^- \*\*Light\*\* track:' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md")
  [ -n "$line" ]
  [[ "${line,,}" == *"no tests"* ]]
  [[ "${line,,}" == *"orchestrator"* ]]
  [[ "${line,,}" == *"same task"* ]]
  [[ "${line,,}" != *"per-task review"* ]]
  [[ "${line,,}" != *"no tester"* ]]
}

@test "given the feature-workflow skill, when reading the numbered steps, then they are exactly Plan, Build, Commit, Branch review and PR in order" {
  mapfile -t names < <(grep -E '^[0-9]+\. \*\*' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md" | sed -E 's/^([0-9]+)\. \*\*([^*]*)\*\*.*/\1 \2/')
  [ "${#names[@]}" -eq 5 ]
  [[ "${names[0]}" == "1 Plan"* ]]
  [[ "${names[1]}" == "2 Build"* ]]
  [[ "${names[2]}" == "3 Commit"* ]]
  [[ "${names[3]}" == "4 Branch review"* ]]
  [[ "${names[4]}" == "5 PR"* ]]
}

@test "given the feature-workflow skill, when reading the old per-task steps, then Test, Implement and Review (Full tasks) are gone" {
  run ! grep -q '\*\*Review\*\* (Full tasks)' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md"
  run ! grep -q '\*\*Test\*\* (Full tasks)' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md"
  run ! grep -q '\*\*Implement\*\* (Full tasks)' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md"
  run ! grep -q 'Tester → Developer → Reviewer' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md"
  run ! grep -qi 'per-task review' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md"
}

@test "given the feature-workflow skill, when reading step 1, then the plan marks each task's track and the plan's Done when criteria" {
  line=$(step_line 1)
  [[ "$line" == "1. **Plan.**"* ]]
  [[ "$line" == *"write-plan"* ]]
  [[ "$line" == *"track"* ]]
  [[ "$line" == *"Done when"* ]]
  [[ "$line" == *"wait for approval"* ]]
}

@test "given the feature-workflow skill, when reading step 2, then Build writes failing tests first and the Tester is only for complex test design" {
  line=$(step_line 2)
  [[ "$line" == "2. **Build** (Full tasks)"* ]]
  [[ "${line,,}" == *"failing tests first"* ]]
  [[ "${line,,}" == *"make them pass"* ]]
  [[ "$line" == *"Orchestrator"* ]]
  [[ "$line" == *"Developer"* ]]
  [[ "${line,,}" == *"complex test design"* ]]
  [[ "${line,,}" == *"edge cases"* ]]
  [[ "${line,,}" == *"mocks of external apis"* ]]
  [[ "${line,,}" == *"tricky state"* ]]
  [[ "$line" == *"Tester first"* ]]
  [[ "${line,,}" == *"approved tests"* ]]
}

@test "given the feature-workflow skill, when reading step 3, then Commit uses the commit-and-pr skill once tests, lint and security checks pass" {
  line=$(step_line 3)
  [[ "$line" == "3. **Commit**"* ]]
  [[ "$line" == *"commit-and-pr"* ]]
  [[ "${line,,}" == *"tests, lint and security checks pass"* ]]
  [[ "$line" == *".ai/lessons-learned.md"* ]]
  [[ "${line,,}" != *"review"* ]]
}

@test "given the feature-workflow skill, when reading step 4, then the Reviewer gets the whole branch diff, Done when and the lint and security results once before the PR" {
  review_ln=$(grep -n -E '^4\. \*\*Branch review' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md" | cut -d: -f1)
  pr_ln=$(grep -n -E '^5\. \*\*PR\.\*\*' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md" | cut -d: -f1)
  [ -n "$review_ln" ]
  [ -n "$pr_ln" ]
  [ "$review_ln" -lt "$pr_ln" ]
  line=$(sed -n "${review_ln}p" "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md")
  [[ "$line" == *"Reviewer"* ]]
  [[ "${line,,}" == *"whole branch diff"* ]]
  [[ "$line" == *"Done when"* ]]
  [[ "${line,,}" == *"lint and security results"* ]]
  [[ "${line,,}" == *"once before the pr"* ]]
}

@test "given the feature-workflow skill, when reading step 4, then it is skipped only when every task was Light" {
  line=$(step_line 4)
  [[ "${line,,}" == *"skip it only when every task was light"* ]]
  [[ "${line,,}" != *"single full"* ]]
}

@test "given the feature-workflow skill, when reading step 4, then fixes are folded in with fixup-commits and the PR never opens with open findings" {
  line=$(step_line 4)
  [[ "$line" == *"fixup-commits"* ]]
  [[ "$line" == *"Open the PR only when the branch review has no open findings"* ]]
}

@test "given the feature-workflow skill, when reading the rules, then delegation is permitted as needed and small tasks are cheaper done directly" {
  line=$(grep -m1 -i 'subagents as needed' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md")
  [ -n "$line" ]
  [[ "${line,,}" == *"parallel work"* ]]
  [[ "${line,,}" == *"noisy output"* ]]
  [[ "${line,,}" == *"independent review"* ]]
  [[ "${line,,}" == *"cheaper done directly"* ]]
}

@test "given the feature-workflow skill, when reading the rules, then there is no Never skip a step rule and open findings still block a commit" {
  run ! grep -q 'Never skip a step' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md"
  grep -q 'Commit only with passing tests and no open review findings' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md"
}

@test "given the AGENTS.md agents table, when reading the Job column, then each row describes the new roles" {
  job() { grep -m1 "^| $1 " "$REAL_ROOT/AGENTS.md" | awk -F'|' '{print tolower($4)}'; }
  j=$(job '`tester`')
  [[ "$j" == *"optional"* ]]
  [[ "$j" == *"complex test design"* ]]
  j=$(job '`developer`')
  [[ "$j" == *"tests first"* ]]
  [[ "$j" == *"make them pass"* ]]
  j=$(job '`reviewer`')
  [[ "$j" == *"branch review"* ]]
  [[ "$j" == *"done when"* ]]
  j=$(job 'Orchestrator (you)')
  [[ "$j" == *"do"* ]]
  [[ "$j" == *"delegat"* ]]
}

@test "given the tester agent, when reading its description, then it is optional and for complex test design while routine tasks get tests from the Developer" {
  line=$(grep -m1 '^description:' "$REAL_ROOT/.claude/agents/tester.md")
  [ -n "$line" ]
  [[ "${line,,}" == *"optional"* ]]
  [[ "${line,,}" == *"complex test design"* ]]
  [[ "${line,,}" == *"edge cases"* ]]
  [[ "${line,,}" == *"external api mocks"* ]]
  [[ "${line,,}" == *"tricky state"* ]]
  [[ "${line,,}" == *"developer"* ]]
  [[ "${line,,}" != *"before the developer"* ]]
}

@test "given the developer agent, when reading its description and body, then it writes failing Given/When/Then tests first unless given the Tester's approved tests" {
  f="$REAL_ROOT/.claude/agents/developer.md"
  line=$(grep -m1 '^description:' "$f")
  [[ "${line,,}" == *"failing tests first"* ]]
  [[ "$line" == *"Light task"* ]]
  body=$(awk 'fm >= 2 {print; next} /^---[[:space:]]*$/ {fm++}' "$f")
  [[ "${body,,}" == *"failing tests first"* ]]
  [[ "$body" == *"Given/When/Then"* ]]
  [[ "$body" == *"Tester's approved tests"* ]]
  [[ "${body,,}" == *"implement"* ]]
}

@test "given the developer agent, when reading its body, then it doesn't weaken tests or change the Tester's approved tests to make them pass" {
  body=$(awk 'fm >= 2 {print; next} /^---[[:space:]]*$/ {fm++}' "$REAL_ROOT/.claude/agents/developer.md")
  [[ "$body" == *"Tester's approved tests"* ]]
  line=$(printf '%s\n' "$body" | grep -i "don't weaken tests" | grep -i 'approved tests' | head -n 1)
  [ -n "$line" ]
  [[ "${line,,}" == *"make them pass"* ]]
}

@test "given the reviewer source, when reading it, then tools is exactly Read, Grep, Glob and disallowedTools is gone" {
  grep -Fxq 'tools: Read, Grep, Glob' "$REAL_ROOT/.claude/agents/reviewer.md"
  run ! grep -q 'disallowedTools' "$REAL_ROOT/.claude/agents/reviewer.md"
}

@test "given the reviewer agent, when reading its description, then it reviews the whole branch before the PR against the plan's Done when" {
  line=$(grep -m1 '^description:' "$REAL_ROOT/.claude/agents/reviewer.md")
  [ -n "$line" ]
  [[ "${line,,}" == *"whole branch"* ]]
  [[ "${line,,}" == *"before the pr"* ]]
  [[ "$line" == *"Done when"* ]]
  [[ "${line,,}" != *"one task"* ]]
}

@test "given the reviewer agent, when reading its body, then it uses the given lint and security results without running commands, checks Done when and skips style" {
  body=$(awk 'fm >= 2 {print; next} /^---[[:space:]]*$/ {fm++}' "$REAL_ROOT/.claude/agents/reviewer.md")
  [[ "${body,,}" == *"lint and security results"* ]]
  [[ "${body,,}" == *"do not run commands"* || "${body,,}" == *"don't run commands"* || "${body,,}" == *"does not run commands"* ]]
  [[ "$body" == *"Done when"* ]]
  [[ "${body,,}" == *"skip style"* ]]
  [[ "${body,,}" != *"run them before reporting"* ]]
}

@test "given the generated Codex reviewer, when reading it, then sandbox_mode stays read-only" {
  grep -qx 'sandbox_mode = "read-only"' "$REAL_ROOT/.codex/agents/reviewer.toml"
  grep -qx 'codex-sandbox: read-only' "$REAL_ROOT/.claude/agents/reviewer.md"
}

@test "given the generated Antigravity reviewer, when reading its tools, then it is read_file only" {
  tools=$(sed -n '/^tools:/,/^---$/p' "$REAL_ROOT/.agents/agents/reviewer.md" | sed '1d;$d' | sed 's/^  - //')
  [ "$tools" = "read_file" ]
}

@test "given the generated Copilot reviewer, when reading its tools line, then it has read and search but no edit, execute or agent tools" {
  line=$(grep -m1 '^tools:' "$REAL_ROOT/.github/agents/reviewer.agent.md")
  [ -n "$line" ]
  [[ "$line" == *'"read"'* ]]
  [[ "$line" == *'"search"'* ]]
  [[ "$line" != *'"edit"'* ]]
  [[ "$line" != *'"execute"'* ]]
}

@test "given the generated reviewer copies, when reading each description, then each mentions the whole branch and Done when" {
  for pair in \
    ".agents/agents/reviewer.md|^description:" \
    ".github/agents/reviewer.agent.md|^description:" \
    ".codex/agents/reviewer.toml|^description = "; do
    line=$(grep -m1 -E "${pair#*|}" "$REAL_ROOT/${pair%%|*}")
    [ -n "$line" ]
    [[ "${line,,}" == *"whole branch"* ]]
    [[ "$line" == *"Done when"* ]]
  done
}

@test "given the write-plan skill, when reading it, then it has a Done when section after Tasks with checkable criteria for the branch review" {
  f="$REAL_ROOT/.agents/skills/write-plan/SKILL.md"
  grep -q '^\*\*Done when:\*\*' "$f"
  done_ln=$(grep -n '^\*\*Done when:\*\*' "$f" | head -n 1 | cut -d: -f1)
  tasks_ln=$(grep -n '^\*\*Tasks:\*\*' "$f" | head -n 1 | cut -d: -f1)
  [ "$done_ln" -gt "$tasks_ln" ]
  sec=$(sed -n "${done_ln},\$p" "$f" | sed -n '1,/^\*\*[A-Z][^*]*:\*\*$/p' | head -n 6)
  [[ "${sec,,}" == *"checkable"* ]]
  [[ "${sec,,}" == *"branch review"* ]]
}

@test "given the write-plan skill, when reading the track legend, then Full is tests first then implementation, the Tester is for complex test design and Light is a direct edit" {
  f="$REAL_ROOT/.agents/skills/write-plan/SKILL.md"
  legend=$(grep -m1 '`Full` =' "$f")
  [ -n "$legend" ]
  [[ "${legend,,}" == *"tests first"* ]]
  [[ "${legend,,}" == *"implementation"* ]]
  [[ "$legend" == *"Tester"* ]]
  [[ "${legend,,}" == *"complex test design"* ]]
  [[ "$legend" == *"`Light` = direct edit"* ]]
  [[ "${legend,,}" != *"per-task review"* ]]
  [[ "$legend" != *"Tester → Developer → Reviewer"* ]]
  run ! grep -qi 'per-task review' "$f"
}

@test "given the commit-and-pr skill, when reading commit step 1, then it checks tests, lint and security pass with no per-task review" {
  f="$REAL_ROOT/.agents/skills/commit-and-pr/SKILL.md"
  line=$(grep -m1 '^1\. ' "$f")
  [[ "${line,,}" == *"tests"* ]]
  [[ "${line,,}" == *"lint"* ]]
  [[ "${line,,}" == *"security"* ]]
  [[ "${line,,}" == *"pass"* ]]
  [[ "${line,,}" != *"review"* ]]
  run ! grep -qi 'per-task review\|task review' "$f"
  run ! grep -qi 'Full: the task review' "$f"
}

@test "given the commit-and-pr skill, when reading the PR section, then it checks the branch review is clean and skipped only when every task was Light" {
  f="$REAL_ROOT/.agents/skills/commit-and-pr/SKILL.md"
  sec=$(awk '/^## /{in_s = ($0 == "## Open the PR")} in_s' "$f")
  [[ "${sec,,}" == *"branch review is clean"* ]]
  [[ "${sec,,}" == *"skipped only when every task was light"* ]]
  [[ "${sec,,}" != *"single full task"* ]]
  grep -q '^description:.*[Tt]ests pass' "$f"
}

@test "given the PR template, when reading the checklist, then the first item ends with 'and the branch review findings are resolved.' and omits the task review" {
  line=$(grep -m1 '^- \[ \] Tests, lint and security checks pass' "$REAL_ROOT/.github/pull_request_template.md")
  [ -n "$line" ]
  [[ "$line" == *"and the branch review findings are resolved." ]]
  [[ "$line" != *"task and branch review"* ]]
}

@test "given README.md, when reading Workflow Overview, then the code line is the Full or Light per task flow ending in branch review and PR" {
  section=$(awk '/^## /{in_s = ($0 == "## Workflow Overview"); next} in_s' "$REAL_ROOT/README.md")
  [ -n "$section" ]
  printf '%s\n' "$section" | grep -Fxq 'Plan approved → per task: Full (tests first → implementation) or Light (direct edit) → commit → next task → branch review → PR'
  [[ "$section" != *"Tester → Developer → Reviewer"* ]]
}


@test "given the feature-workflow skill, when reading the Light track, then a Light change that breaks a pinning test is fixed by the Orchestrator in the same task" {
  line=$(grep -i 'light' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md" | grep -i 'test' | grep -i 'same task' | head -n 1)
  [ -n "$line" ]
  [[ "${line,,}" == *"orchestrator"* ]]
}

@test "given the write-plan skill, when reading the task table, then it has a Track column and explains Full and Light" {
  f="$REAL_ROOT/.agents/skills/write-plan/SKILL.md"
  hdr=$(grep -m1 -E '^\| *#' "$f")
  [ -n "$hdr" ]
  [[ "$hdr" == *"Track"* ]]
  grep -q 'Full' "$f"
  grep -q 'Light' "$f"
}

@test "given the real repo, when running sync-agent-files.sh --check, then the generated skills and agents are in sync" {
  run bash "$REAL_ROOT/scripts/sync-agent-files.sh" --check
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "given the feature-workflow skill, when a task mixes tracks or the track is unclear, then it is Full" {
  grep -qi 'touches anything on the Full list is Full' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md"
  grep -qi 'when unsure, choose Full' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md"
  grep -qi 'when unsure, choose Full' "$REAL_ROOT/.agents/skills/write-plan/SKILL.md"
}

@test "given the developer agent, when it gets a Light task, then it makes only the described edit and keeps the tests passing" {
  grep -q '^description:.*Light task' "$REAL_ROOT/.claude/agents/developer.md"
  grep -q '^- On a Light task: write no tests; make only the edit described and keep the existing tests passing\.$' "$REAL_ROOT/.claude/agents/developer.md"
}

# --- handoffs and the Tool Caller

@test "given the feature-workflow skill, when reading the handoff rule, then handoffs give file paths, the diff and the commands, never pasted file contents" {
  line=$(grep -m1 '^- Every handoff' "$REAL_ROOT/.agents/skills/feature-workflow/SKILL.md")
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

# --- lean instructions --------------------------------------------------------

@test "given AGENTS.md, when reading it, then it stays short and the workflow lives in the feature-workflow skill" {
  [ "$(wc -l < "$REAL_ROOT/AGENTS.md")" -le 80 ]
  grep -q '^## Commands' "$REAL_ROOT/AGENTS.md"
  grep -q 'follow the `feature-workflow` skill' "$REAL_ROOT/AGENTS.md"
  run ! grep -qE '^[0-9]+\. \*\*' "$REAL_ROOT/AGENTS.md"
  [ -f "$REAL_ROOT/.claude/skills/feature-workflow/SKILL.md" ]
}

@test "given AGENTS.md, when reading it, then it gives the Goal, Context, Constraints and Done when prompt pattern" {
  line=$(grep -m1 'Goal, Context' "$REAL_ROOT/AGENTS.md")
  [[ "$line" == *"Constraints"* ]]
  [[ "$line" == *"Done when"* ]]
}

@test "given the instruction sources, when searching for booster words, then there are none" {
  run ! grep -nE '\bNever\b|NEVER|IMPORTANT|\bMUST\b|CRITICAL|ALWAYS' "$REAL_ROOT/AGENTS.md" "$REAL_ROOT"/.claude/agents/*.md "$REAL_ROOT"/.agents/skills/*/SKILL.md
}

# --- scoped rules -------------------------------------------------------------

@test "given the real repo, when reading .claude/rules/bats-tests.md, then it scopes to the bats tests and the helper and has a description" {
  f="$REAL_ROOT/.claude/rules/bats-tests.md"
  [ -f "$f" ]
  fm=$(awk '/^---[ \t]*$/ { if (++n == 2) exit; next } n == 1' "$f")
  [[ "$fm" == *"description:"* ]]
  paths=$(printf '%s\n' "$fm" | sed -n 's/^[[:space:]]*-[[:space:]]*//p' | tr -d "\"'" )
  [ "$paths" = "$(printf 'test/**/*.bats\ntest/test_helper.bash')" ]
}

@test "given the bats rule body, when reading it, then it covers run !, the \$output reset, anchoring doc tests and stubbing tools via PATH" {
  f="$REAL_ROOT/.claude/rules/bats-tests.md"
  [ -f "$f" ]
  grep -Fq 'run !' "$f"
  grep -Fq '$output' "$f"
  grep -Fq 'PATH' "$f"
  grep -qi 'anchor' "$f"
  grep -qi 'exact line' "$f"
}

@test "given the generated bats rule, when reading it, then it is a glob rule with both globs, a description and the marker" {
  f="$REAL_ROOT/.agents/rules/bats-tests.md"
  [ -f "$f" ]
  grep -Fxq 'trigger: glob' "$f"
  grep -Fxq 'globs: "test/**/*.bats, test/test_helper.bash"' "$f"
  grep -q '^description: "..*"$' "$f"
  grep -Fxq '<!-- Generated from .claude/rules/bats-tests.md by scripts/sync-agent-files.sh. Edit that file instead. -->' "$f"
}

@test "given the real repo, when running sync-agent-files.sh --check, then the generated rules are in sync too" {
  [ -f "$REAL_ROOT/.agents/rules/bats-tests.md" ]
  run bash "$REAL_ROOT/scripts/sync-agent-files.sh" --check
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "given .claude/settings.json, when reading permissions.deny, then it blocks edits to the generated rules folder" {
  settings_py 'assert "Edit(/.agents/rules/**)" in d["permissions"]["deny"], d["permissions"]["deny"]'
}

@test "given AGENTS.md, when reading the generated-files rule, then it lists .agents/rules/" {
  rule=$(grep -m1 '^- Generated files:' "$REAL_ROOT/AGENTS.md")
  [ -n "$rule" ]
  list=${rule%%. *}
  [[ "$list" == *".agents/rules/"* ]]
}

@test "given README.md, when reading What's Included, then it has rows for .claude/rules/ and .agents/rules/" {
  grep -q '^| `.claude/rules/`' "$REAL_ROOT/README.md"
  grep -q '^| `.agents/rules/`' "$REAL_ROOT/README.md"
}

@test "given README.md, when reading the Customization section, then a Rules bullet explains paths becoming globs" {
  sec=$(awk '/^## /{in_s = ($0 == "## Customization")} in_s' "$REAL_ROOT/README.md")
  line=$(printf '%s\n' "$sec" | grep -m1 '^- \*\*Rules\*\*')
  [ -n "$line" ]
  [[ "$line" == *".claude/rules/"* ]]
  [[ "$line" == *"paths"* ]]
  [[ "$line" == *"globs"* ]]
}

@test "given README.md, when reading the AI Tool Support table, then Antigravity lists .agents/rules/ and Claude Code lists .claude/rules/" {
  sec=$(awk '/^## /{in_s = ($0 == "## AI Tool Support")} in_s' "$REAL_ROOT/README.md")
  [ -n "$sec" ]
  ag=$(printf '%s\n' "$sec" | grep -m1 '^| Antigravity CLI |')
  cc=$(printf '%s\n' "$sec" | grep -m1 '^| Claude Code |')
  [[ "$ag" == *".agents/rules/"* ]]
  [[ "$cc" == *".claude/rules/"* ]]
}

# --- Codex settings, code_review.md ------------------------------------------

@test "given the real agents, when reading codex-reasoning-effort, then tester and developer are medium, reviewer high and tool-caller low" {
  grep -qx 'codex-reasoning-effort: medium' "$REAL_ROOT/.claude/agents/tester.md"
  grep -qx 'codex-reasoning-effort: medium' "$REAL_ROOT/.claude/agents/developer.md"
  grep -qx 'codex-reasoning-effort: high' "$REAL_ROOT/.claude/agents/reviewer.md"
  grep -qx 'codex-reasoning-effort: low' "$REAL_ROOT/.claude/agents/tool-caller.md"
}

@test "given the generated Codex agents, when parsing them, then each carries its model_reasoning_effort" {
  for pair in tester:medium developer:medium reviewer:high tool-caller:low; do
    n=${pair%%:*}; v=${pair##*:}
    f="$REAL_ROOT/.codex/agents/$n.toml"
    grep -qx "model_reasoning_effort = \"$v\"" "$f"
    python3 -I -c 'import sys, tomllib; d = tomllib.load(open(sys.argv[1], "rb")); assert d["model_reasoning_effort"] == sys.argv[2]' "$f" "$v"
  done
}

@test "given .codex/config.toml, when parsing it, then it sets workspace-write and on-request, not a model, and documents trust and ~/.codex/config.toml" {
  f="$REAL_ROOT/.codex/config.toml"
  [ -f "$f" ]
  run ! grep -q 'Generated from' "$f"
  python3 -I - "$f" <<'PY'
import sys, tomllib
d = tomllib.load(open(sys.argv[1], "rb"))
assert d.get("sandbox_mode") == "workspace-write", d
assert d.get("approval_policy") == "on-request", d
assert "model" not in d, d
PY
  comments=$(grep '^[[:space:]]*#' "$f")
  [[ "$comments" == *"trusted"* ]]
  [[ "$comments" == *"~/.codex/config.toml"* ]]
}

@test "given the real repo, when running sync-agent-files.sh --check, then .codex/config.toml is not flagged" {
  run --separate-stderr sh "$REAL_ROOT/scripts/sync-agent-files.sh" --check
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"config.toml"* ]]
}

@test "given code_review.md, when reading it, then it covers Done when, correctness, tests, security, skipping style and the finding format" {
  f="$REAL_ROOT/code_review.md"
  [ -f "$f" ]
  grep -qi 'done when' "$f"
  grep -qi 'edge case' "$f"
  grep -qi 'correctness' "$f"
  grep -qi 'right reason' "$f"
  grep -qi 'security' "$f"
  grep -qi 'style' "$f"
  grep -q 'file:line' "$f"
  grep -qi 'severity' "$f"
  grep -qi 'failure scenario' "$f"
}

@test "given AGENTS.md, when reading it, then one line references code_review.md for review" {
  line=$(grep -m1 'code_review\.md' "$REAL_ROOT/AGENTS.md")
  [ -n "$line" ]
  [[ "$line" == *"review"* ]]
  [ "$(grep -c 'code_review\.md' "$REAL_ROOT/AGENTS.md")" -eq 1 ]
}

@test "given the reviewer, when reading its source and generated copies, then the body tells it to follow code_review.md" {
  for f in .claude/agents/reviewer.md .agents/agents/reviewer.md .github/agents/reviewer.agent.md .codex/agents/reviewer.toml; do
    [ -f "$REAL_ROOT/$f" ]
    grep -q 'code_review\.md' "$REAL_ROOT/$f"
  done
  body=$(awk '/^---[ \t]*$/ { fm++; next } fm >= 2' "$REAL_ROOT/.claude/agents/reviewer.md")
  [[ "$body" == *"code_review.md"* ]]
}

@test "given README.md, when reading Customization, then Models documents codex-reasoning-effort and all its allowed values" {
  sec=$(awk '/^## /{in_s = ($0 == "## Customization")} in_s' "$REAL_ROOT/README.md")
  line=$(printf '%s\n' "$sec" | grep -m1 '^  - `codex-reasoning-effort:`')
  [ -n "$line" ]
  for v in low medium high xhigh max ultra; do
    [[ "$line" == *"\`$v\`"* ]]
  done
  [[ "$line" == *"model_reasoning_effort"* ]]
}

@test "given README.md, when reading What's Included, then it has rows for .codex/config.toml and code_review.md" {
  row=$(grep -m1 '^| `.codex/config.toml`' "$REAL_ROOT/README.md")
  [ -n "$row" ]
  [[ "$row" == *"trusted"* ]]
  grep -q '^| `code_review.md`' "$REAL_ROOT/README.md"
}

@test "given .gitignore, when checking .codex/config.toml, then it is not ignored so the template ships it" {
  run git -C "$REAL_ROOT" check-ignore -q .codex/config.toml
  [ "$status" -eq 1 ]
  run git -C "$REAL_ROOT" check-ignore -q .codex/session.json
  [ "$status" -eq 0 ]
}
