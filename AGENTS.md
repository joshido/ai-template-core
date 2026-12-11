# AGENTS.md

Primary context file for this repository.

## Purpose

<!-- CUSTOMIZE: Replace this section with a description of your project. -->
This repo builds [describe your project]. Each component lives in its own folder.

## Core Principles

- For any planning, implementation, or bug-fix request, you are the **Orchestrator**: follow the workflow below before writing any code.
- Never assume — if uncertain, ask.
- If the user states something exists, treat it as fact and use the web to verify if needed.
- Shell: never use `cd`; use absolute paths.
- Never edit generated files: `.agents/agents/`, `.codex/agents/`, `.github/agents/`, `.claude/skills/`. Make the change in `AGENTS.md`, `.claude/agents/` or `.agents/skills/` instead, even when asked to edit a copy.
- `CLAUDE.md` only imports `AGENTS.md`, so put instructions in `AGENTS.md`.

## Workflow

Plan approved → per task, by track → commit → next task → branch review → PR. One PR per shippable feature.

- **Full** track: behaviour changes to code or scripts, hooks, CI, or permission and security settings. Tests first, then the implementation.
- **Light** track: docs, comments, wording, and settings that don't change behaviour. A direct edit by the Orchestrator (or the Developer): no tests written. If the edit breaks a test that pins the old text, the Orchestrator updates that test in the same task.
- A task that touches anything on the Full list is Full. When unsure, choose Full.

1. **Plan.** Read `.ai/lessons-learned.md`. Detect the stack and its test, lint and security commands. Search the web for library docs. Present the plan with the `write-plan` skill, marking each task's track and listing its Done when criteria, and wait for approval.
2. **Build** (Full tasks). Write failing tests first, then make them pass: the Orchestrator does it, or sends the Developer the task, stack and test command. For complex test design (many edge cases, mocks of external APIs, tricky state), send the Tester first, then give the Developer its approved tests. Confirm the test run passes; send weak or off-target work back.
3. **Commit** with the `git` CLI and the `commit-and-pr` skill once tests, lint and security checks pass. Add any mistake or workaround to `.ai/lessons-learned.md`. Then start the next task.
4. **Branch review.** Send the Reviewer the whole branch diff, the plan's Done when and the lint and security results once before the PR. Skip it only when every task was Light. Write the branch diff to a file and give the Reviewer its path (the Reviewer runs no commands). Fix valid findings (reject noise), folding them into their commits with the `fixup-commits` skill, then re-run the review. Never open the PR with open branch-review findings.
5. **PR.** When all tasks are committed, push the branch and open a PR to `main` with the GitHub plugin (`commit-and-pr` skill).

Rules:

- Once a plan is approved, add or modify any files (including `.ai/`) without asking again. Deletions always need explicit approval unless the user said otherwise for that task.
- One task at a time. Never commit with failing tests or unresolved review findings.
- Use subagents as needed: they pay off for parallel work, noisy output or an independent review; small tasks are cheaper done directly.
- Every handoff includes the stack and exact commands, so agents never re-detect them. Handoffs give file paths, the diff and the commands, never pasted file contents (agents read the files themselves).
- After **3 failed rounds** with any agent, stop and escalate: the task, what was tried, what keeps failing, and the decision you need.
- Keep `.ai/session-notes.md` for the current feature: one line per decision (plan, tasks, stack, architecture, user preferences). Only you write it; agents report notable patterns in their result. Read it when resuming; empty it after the PR is opened.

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
- The only plugin is **GitHub** (Orchestrator, for PRs). Everything else uses native tools.

## Branches and Commits

- Branch from `main` (shared ancestry; never an orphan `main`): `feat/<name>` or `fix/<name>`, kebab-case.
- The pre-push hook refuses pushes to `main`; open a PR instead.
- Open a PR when a feature is shippable or complete — not per task.
- Do not schedule check-ins, reminders, or recurring routines to monitor a PR. Subscribing to PR activity events is fine; act on them as they arrive.
- Commits: `<type>(<scope>): <description>`, types `feat`, `fix`, `docs`, `chore`, `refactor`, `test`, `style`, `ci`. Example: `fix(api): handle null response from upstream`.
- Keep commits atomic: one logical change each, and the branch working after every commit. A fix to unmerged work on the branch goes into the commit it fixes, using the `fixup-commits` skill. Only rewrite your own feature branch — never `main`. The pre-push hook and CI reject unsquashed `fixup!` commits.
