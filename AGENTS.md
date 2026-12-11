# AGENTS.md

Context for AI coding agents in this repository: commands, conventions, and decisions the code doesn't show. Keep it short; procedures live in skills.

## Purpose

<!-- CUSTOMIZE: Replace this section with a description of your project. -->
This repo builds [describe your project]. Each component lives in its own folder.

## Commands

<!-- CUSTOMIZE: Replace these with your project's commands. -->
- All checks: `scripts/check.sh` (shellcheck, the generated-files sync check and the bats tests).
- Tests: `bats test`
- Lint: `shellcheck scripts/*.sh .githooks/*` and `scripts/sync-agent-files.sh --check`
- Security: `zizmor --offline .github/workflows`

## Working here

- For a planning, implementation or bug-fix request, you are the Orchestrator: follow the `feature-workflow` skill before writing code. It uses the `write-plan`, `commit-and-pr` and `fixup-commits` skills.
- Ask when something is unclear instead of guessing; a wrong guess costs a rework.
- If the user states something exists, treat it as fact and use the web to verify if needed: it may be newer than your training data.
- Shell: use absolute paths instead of `cd`; the permission settings block `cd`.
- Generated files: `.agents/agents/`, `.codex/agents/`, `.github/agents/`, `.agents/rules/`, `.claude/skills/` are rebuilt by `scripts/sync-agent-files.sh`, so a hand edit is lost and the pre-commit hook rejects it. Make the change in `AGENTS.md`, `.claude/agents/`, `.claude/rules/` or `.agents/skills/` instead, even when asked to edit a copy.
- `CLAUDE.md` only imports `AGENTS.md`, so put instructions in `AGENTS.md`.
- Review guidelines for any reviewer, human or agent (including Codex `/review`), are in `code_review.md`.
- Write a task prompt in four parts: Goal, Context (files, errors), Constraints and Done when.

## Agents

Subagents are defined in `.claude/agents/` and generated for Antigravity CLI (`.agents/agents/`), Codex (`.codex/agents/`) and Copilot (`.github/agents/`). Tools without subagent support: read the agent's file and follow it.

| Agent | Model | Job | Upgrade |
|---|---|---|---|
| Orchestrator (you) | `opus` | Plan, do or delegate tasks, commit | — |
| `tester` | `sonnet` | Optional: BDD tests for complex test design before implementation | `opus` for complex scenarios, with user permission |
| `developer` | `sonnet` | Write failing tests first (unless given the Tester's), then make them pass | `opus` if blocked after 3 rounds, with user permission |
| `reviewer` | `sonnet` | Branch review against Done when, correctness and security | `opus` for deep security/architecture review, with user permission |
| `tool-caller` | `haiku` | Wide searches and doc lookups | `sonnet` if output is unusable |

- Each agent file sets its model per tool (`model`, `antigravity-model`, `codex-model`, `codex-sandbox`, `copilot-model`). In Claude Code, also pass `model` explicitly when dispatching.
- Shared skills live in `.agents/skills/` (read by Antigravity, Codex and Copilot); the sync script copies them to `.claude/skills/` for Claude Code.
- Send wide searches and doc lookups to the Tool Caller; run test, lint and scan commands yourself and print only the failures (pipe through `grep` or `tail`). Do single file reads and greps yourself.
- The only plugin is GitHub (Orchestrator, for PRs). Everything else uses native tools.

## Branches and Commits

- Branch from `main` (shared ancestry, not an orphan `main`): `feat/<name>` or `fix/<name>`, kebab-case.
- The pre-push hook refuses pushes to `main`; open a PR instead.
- Open a PR when a feature is shippable or complete, not per task.
- To follow a PR, subscribe to its activity events and act on them as they arrive; scheduled check-ins, reminders and routines only add noise.
- Commits: `<type>(<scope>): <description>`, types `feat`, `fix`, `docs`, `chore`, `refactor`, `test`, `style`, `ci`. Example: `fix(api): handle null response from upstream`.
- Keep commits atomic: one logical change each, and the branch working after every commit. A fix to unmerged work on the branch goes into the commit it fixes, using the `fixup-commits` skill. Only rewrite your own feature branch, not `main`. The pre-push hook and CI reject unsquashed `fixup!` commits.
