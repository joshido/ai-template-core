# AI Workflow Template (Core — Plugin-Free)

A project-agnostic four-agent AI development workflow for Claude Code, Antigravity CLI, GitHub Copilot and OpenAI Codex. This is the **plugin-free variant**: only the GitHub plugin is used (for PR creation); everything else uses native tools.

> **Full plugin version** (Superpowers, Context7, Code Review, and more): [joshido/ai-template](https://github.com/joshido/ai-template)

## What's Included

| File | Purpose |
|------|---------|
| `AGENTS.md` | Short shared context — commands, conventions and decisions; the workflow itself is the `feature-workflow` skill |
| `CLAUDE.md` | Import-only file (`@AGENTS.md`) so Claude Code reads `AGENTS.md` |
| `.claude/agents/` | Subagents: tester, developer, reviewer, tool-caller |
| `.agents/agents/`, `.codex/agents/`, `.github/agents/` | Generated Antigravity CLI, Codex and Copilot versions of the subagents — never edit by hand |
| `.codex/config.toml` | Hand-written Codex project settings (`workspace-write` sandbox, `on-request` approvals); Codex loads it only for trusted projects, so personal defaults such as the model go in `~/.codex/config.toml` |
| `code_review.md` | Review guidelines shared by the Reviewer agent and Codex `/review` |
| `.claude/rules/` | Scoped rules for Claude Code, each limited to the files in its `paths:`; `bats-tests.md` holds the bats conventions |
| `.agents/rules/` | Generated Antigravity CLI versions of the rules — never edit by hand |
| `.agents/skills/` | Shared skills: `feature-workflow` (the Orchestrator's plan-to-PR workflow), `write-plan`, `commit-and-pr`, `fixup-commits` |
| `.claude/skills/` | Generated copies of the shared skills for Claude Code — never edit by hand |
| `.ai/lessons-learned.md` | Short log of repeated mistakes and workarounds, and how to avoid them |
| `.ai/session-notes.md` | Orchestrator notes for the current feature (created on first use) |
| `.claude/settings.json` | Claude Code settings: enables the GitHub plugin, sets permissions (allows the test and lint commands but not git commands, so hooks can't be skipped silently; blocks edits to generated agent files and `cd`), and runs `install-hooks.sh` at session start |
| `.agents/hooks.json` | Antigravity CLI SessionStart hook; runs `install-hooks.sh` |
| `.github/hooks/install-hooks.json` | Copilot cloud agent and CLI sessionStart hook; runs `install-hooks.sh` |
| `scripts/sync-agent-files.sh` | Regenerates the Antigravity, Codex and Copilot agents and the Claude Code skill copies |
| `.githooks/pre-commit` | Runs the sync script on every commit; blocks commits that edit a generated file by hand |
| `.githooks/pre-push` | Blocks pushes to `main` and pushing unsquashed `fixup!`/`squash!`/`amend!` commits |
| `.githooks/commit-msg` | Blocks commits whose subject is not a Conventional Commit |
| `scripts/check.sh` | Runs shellcheck, the generated-files check and the bats suite; the single entry point used by CI |
| `scripts/stop-check.sh` | Opt-in Claude Code Stop hook: runs `scripts/check.sh` when a session ends with uncommitted changes (only if `CHECK_ON_STOP=1`) |
| `scripts/check-no-fixups.sh` | Fixup check shared by the pre-push hook and CI |
| `scripts/check-commit-messages.sh` | Conventional Commits check shared by the commit-msg hook and CI |
| `scripts/install-hooks.sh` | Enables `.githooks` without overwriting an existing hook setup |
| `.github/workflows/agent-files.yml` | CI check that all generated files are in sync |
| `.github/workflows/commits.yml` | CI check that a PR has no unsquashed fixup commits and every commit subject is a Conventional Commit |
| `.github/ISSUE_TEMPLATE/` | Bug and Feature issue forms; they set the issue type when your account or organization has Bug and Feature types |
| `.github/pull_request_template.md` | PR description template with a merge checklist |
| `test/` | Bats tests for this template's own scripts and files |
| `.github/workflows/checks.yml` | CI: shellcheck, the bats tests and zizmor |
| `.github/dependabot.yml` | Weekly updates for the pinned GitHub Actions |
| `.gitignore` | Ignores secrets (`.env`), personal tool settings and local state |

## How to Use

1. Copy all files into the root of your new repository.
2. Enable the git hooks once per clone: `scripts/install-hooks.sh`. Claude Code, Antigravity CLI, and Copilot's cloud agent and CLI run it at session start (Copilot's hook is bash-only, so on Windows run the script yourself). It never overwrites an existing `core.hooksPath` or custom hooks; if you have them, it tells you to call `.githooks/pre-commit`, `.githooks/pre-push` and `.githooks/commit-msg` from your own hooks.
3. Replace the `<!-- CUSTOMIZE -->` section in `AGENTS.md` with a description of your project, then commit.
4. The `test/` folder, `checks.yml`, `scripts/check.sh` and the `bats-tests` rule (`.claude/rules/bats-tests.md`) are for this template itself (its README, plugin list and settings). Before you edit those files or delete this README, replace `test/` and the commands in `scripts/check.sh` and in the `## Commands` section of `AGENTS.md` with your own, and replace or delete the rule. Otherwise CI, and the Stop hook if you turn it on, fail.
5. Empty `.ai/lessons-learned.md` below its header: the entries there are this template's own lessons.
6. Add your permissions to `.claude/settings.json` (Claude Code installs the listed plugins after you trust the folder) and `.codex/config.toml`, and your review standards to `code_review.md`. Personal preferences go in the files listed under Customization; set `CHECK_ON_STOP=1` there if you want Claude Code to run the checks before it stops.
7. Delete this README or replace it with your project README.

## Customization

- **Workflow** → edit `.agents/skills/feature-workflow/SKILL.md`; project context and conventions go in `AGENTS.md`. Keep `AGENTS.md` short: commands, conventions and decisions the code doesn't show, with the reason for each rule. Run `scripts/sync-agent-files.sh` (or just commit) to update the agent copies.
- **Skills** → add or edit `.agents/skills/<name>/SKILL.md`, then commit; only `SKILL.md` is copied to `.claude/skills/`.
- **Rules** → add or edit `.claude/rules/<name>.md` (optional `description:` and a `paths:` list), then commit. Antigravity gets `.agents/rules/<name>.md`: `paths` become its `globs`, and a rule without paths is always on. Only a block `paths:` list of plain or double-quoted globs (no commas, inner quotes, trailing comments or single quotes), a single-line `description:`, closed frontmatter and top-level files are supported; anything else is rejected.
- **Agent behavior** → edit the file in `.claude/agents/`, then commit. The Antigravity, Codex and Copilot versions keep `name` and `description`; Antigravity and Copilot also keep `tools` (mapped to each tool's names), while Codex limits access with `codex-sandbox`. Antigravity has no file-search or web-fetch tool, so Glob, Grep and WebFetch are dropped from its agents (search goes through `run_command`). The reviewer is made read-only with a `tools:` allowlist (Read, Grep, Glob). `disallowedTools:` is the general option that removes tools from the default set; the Antigravity and Copilot versions get an explicit list without them, and the Copilot list keeps the GitHub MCP tools (`github/*`) but no other MCP servers. Copilot groups tools, so disallowing Write or Edit removes all editing and disallowing Grep or Glob removes all search.
- **Personal preferences** → keep them out of the shared files: `CLAUDE.local.md` (Claude Code, git-ignored) and `.claude/settings.local.json` for this repo, `~/.claude/CLAUDE.md` for all your projects, `~/.codex/AGENTS.md` for Codex, and the global rules in Antigravity CLI's Customizations.
- **Check on stop** → opt in by setting `CHECK_ON_STOP=1`, for example in `.claude/settings.local.json` under `"env"`; Claude Code then runs `scripts/check.sh` when a session stops with uncommitted changes and keeps working if it fails.
- **Models** → set per tool in each file in `.claude/agents/`:
  - `model:` — Claude Code alias (`opus`, `sonnet`, `haiku`), resolves to the latest release. To pin a version, set `ANTHROPIC_DEFAULT_OPUS_MODEL`, `ANTHROPIC_DEFAULT_SONNET_MODEL` or `ANTHROPIC_DEFAULT_HAIKU_MODEL`.
  - `antigravity-model:` — `inherit`, `flash` or `pro`; copied to the Antigravity agent's `model`. Other values make Antigravity skip the agent, so the sync script rejects them.
  - `copilot-model:` — a Copilot model name such as `Claude Sonnet 5.5 (copilot)`; copied to the Copilot agent's `model`. Copilot has no aliases, so update these when models change, and check that the model is available where you use it: [supported models](https://docs.github.com/en/copilot/reference/ai-models/supported-models).
  - `codex-model:` — a Codex model name; copied to the Codex agent's `model`.
  - `codex-sandbox:` — `read-only`, `workspace-write` or `danger-full-access`; copied to the Codex agent's `sandbox_mode`. The sync script rejects other values.
  - `codex-reasoning-effort:` — `low`, `medium`, `high`, `xhigh`, `max` or `ultra`; copied to the Codex agent's `model_reasoning_effort`. The sync script rejects other values. Remove the line to inherit the Codex default.
  - Remove a line to use that tool's default model.

## Upgrading from an older copy

Delete `GEMINI.md` and the `.gemini/` folder, replace `CLAUDE.md` with the import-only version (it only imports `@AGENTS.md`), and rename `gemini-model:` to `antigravity-model:` in `.claude/agents/`. Delete the old plan template in `.ai/` (now the `write-plan` skill) and the old `.github/ISSUE_TEMPLATE/bug_report.md` and `feature_request.md` (now the `bug.yml` and `feature.yml` forms). Then run `scripts/sync-agent-files.sh` to create `.codex/agents/` and `.claude/skills/`.

From a copy without the `feature-workflow` skill:

1. Copy `scripts/check.sh`, `scripts/stop-check.sh`, `.githooks/pre-push`, `code_review.md`, `.codex/config.toml`, `.claude/rules/` and `.agents/skills/feature-workflow/`.
2. Replace `AGENTS.md` with the new short version and move your project's own sections into it. The workflow now lives in the `feature-workflow` skill, so an old `AGENTS.md` would carry a second, outdated workflow.
3. Update `.claude/agents/`, `.agents/skills/`, `.github/pull_request_template.md` and `.github/workflows/checks.yml` (it now runs `scripts/check.sh`).
4. In `.claude/settings.json`, add the `Stop` hook, the `Bash(scripts/check.sh)` allow and the `Edit(/.agents/rules/**)` deny. In `.gitignore`, add `!.codex/config.toml` after `.codex/*`, or the config is silently ignored.
5. Run `scripts/sync-agent-files.sh` to create `.agents/rules/` and the new skill copy.

## AI Tool Support

| Tool | Reads |
|------|-------|
| Claude Code | `CLAUDE.md` + `.claude/agents/` + `.claude/rules/` + `.claude/skills/` + `.claude/settings.json` |
| Antigravity CLI | `AGENTS.md` + `.agents/agents/` + `.agents/rules/` + `.agents/skills/` + `.agents/hooks.json` |
| GitHub Copilot | `AGENTS.md` + `.github/agents/` + `.agents/skills/` + `.github/hooks/` |
| OpenAI Codex | `AGENTS.md` + `.codex/agents/` + `.codex/config.toml` + `.agents/skills/` + `code_review.md` (for `/review`) |

## Workflow Overview

```
Plan approved → per task: Full (tests first → implementation) or Light (direct edit) → commit → next task → branch review → PR
```
