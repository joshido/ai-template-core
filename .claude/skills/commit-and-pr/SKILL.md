---
name: commit-and-pr
description: Commit a finished task with a Conventional Commits message, then push and open the pull request when the feature is complete. Use after a task's tests pass and its review is clean.
---

<!-- Generated from .agents/skills/commit-and-pr/SKILL.md by scripts/sync-agent-files.sh. Edit that file instead. -->

# Commit and open the PR

## Commit each task

1. Check that the tests pass and the review the task's track requires has no open findings (Full: the task review; Light: no per-task review). Never commit otherwise.
2. Stage only the files that belong to this task. Generated agent and skill files are staged by the pre-commit hook.
3. Write the message as `<type>(<scope>): <description>`:
   - Types: `feat`, `fix`, `docs`, `chore`, `refactor`, `test`, `style`, `ci`.
   - Description: imperative, lower case, no final period. Example: `fix(api): handle null response from upstream`.
   - Add a body when the why isn't obvious from the diff.
4. Keep each commit atomic: one logical change, and the branch working after it.
5. Add any mistake or workaround from the task to `.ai/lessons-learned.md`, in the same commit.
6. A fix to a commit that isn't merged yet goes into that commit; use the `fixup-commits` skill.

## Open the PR

Open one PR per shippable feature, not per task.

1. Check that the branch review is clean (skipped only for a single Full task). Push the feature branch (`feat/<name>` or `fix/<name>`). Never push to `main`.
2. Open a PR to `main` with the GitHub plugin, or `gh` if the plugin isn't available. Fill in the repository's PR template if it has one.
3. Subscribe to the PR's activity if your tool supports it. Don't schedule check-ins, reminders or recurring routines to monitor it.
