---
name: feature-workflow
description: The Orchestrator's workflow for a feature or bug fix, from plan to PR (tracks, build, commit, branch review). Use for any planning, implementation or bug-fix request, before writing code.
---

<!-- Generated from .agents/skills/feature-workflow/SKILL.md by scripts/sync-agent-files.sh. Edit that file instead. -->

# Feature workflow

Plan approved → per task, by track → commit → next task → branch review → PR. One PR per shippable feature.

## Tracks

- **Full** track: behaviour changes to code or scripts, hooks, CI, or permission and security settings. Tests first, then the implementation.
- **Light** track: docs, comments, wording, and settings that don't change behaviour. A direct edit by the Orchestrator (or the Developer): no tests written. If the edit breaks a test that pins the old text, the Orchestrator updates that test in the same task.
- A task that touches anything on the Full list is Full. When unsure, choose Full: a missed behaviour change costs more than a test.

## Steps

1. **Plan.** Read `.ai/lessons-learned.md`. Detect the stack and its test, lint and security commands. Search the web for library docs. Present the plan with the `write-plan` skill, marking each task's track and listing its Done when criteria, and wait for approval.
2. **Build** (Full tasks). Write failing tests first, then make them pass: the Orchestrator does it, or sends the Developer the task, stack and test command. For complex test design (many edge cases, mocks of external APIs, tricky state), send the Tester first, then give the Developer its approved tests. Confirm the test run passes; send weak or off-target work back.
3. **Commit** with the `git` CLI and the `commit-and-pr` skill once tests, lint and security checks pass. Add a lesson to `.ai/lessons-learned.md` when a mistake repeated or needed a workaround. Then start the next task.
4. **Branch review.** Write the whole branch diff to a file and send the Reviewer its path, the plan's Done when and the lint and security results, once before the PR (the Reviewer runs no commands). Skip it only when every task was Light. Fix valid findings (reject noise), folding them into their commits with the `fixup-commits` skill, then re-run the review. Open the PR only when the branch review has no open findings.
5. **PR.** When all tasks are committed, push the branch and open a PR to `main` with the GitHub plugin (`commit-and-pr` skill).

## Rules

- Once a plan is approved, add or modify any files (including `.ai/`) without asking again. Deletions need the user's explicit approval unless they said otherwise for that task, because a deletion is the hardest change to notice and undo.
- One task at a time. Commit only with passing tests and no open review findings, so every commit leaves the branch working.
- Use subagents as needed: they pay off for parallel work, noisy output or an independent review; small tasks are cheaper done directly.
- Every handoff includes the stack and exact commands, so agents never re-detect them. Handoffs give file paths, the diff and the commands, never pasted file contents (agents read the files themselves).
- After 3 failed rounds with any agent, stop and escalate: the task, what was tried, what keeps failing, and the decision you need.
- Keep `.ai/session-notes.md` for the current feature: one line per decision (plan, tasks, stack, architecture, user preferences), so a new session can resume. Only you write it; agents report notable patterns in their result. Read it when resuming; empty it after the PR is opened.
