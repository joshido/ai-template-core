---
name: fixup-commits
description: Fold a fix into the unmerged commit it belongs to instead of adding a new fix commit. Use when a review finding or bug concerns work already committed on the current feature branch.
---

<!-- Generated from .agents/skills/fixup-commits/SKILL.md by scripts/sync-agent-files.sh. Edit that file instead. -->

# Fold a fix into its commit

Only rewrite your own feature branch, never `main` or a branch someone else works on.

1. Find the commit that introduced the problem: `git log --oneline origin/main..HEAD`.
2. Make the fix, stage it, and commit it as a fixup of that commit: `git commit --fixup=<sha>`.
3. Squash it in: `GIT_SEQUENCE_EDITOR=: git rebase -i --autosquash origin/main`.
4. Check that the tests still pass on the rewritten branch.
5. If the branch was already pushed, update it with `git push --force-with-lease`, never a plain `--force`.

The pre-push hook and CI reject branches that still contain `fixup!`, `squash!` or `amend!` commits.
