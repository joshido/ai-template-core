---
name: write-plan
description: Format an implementation plan for the user's approval. Use when presenting a plan, before any tests or code are written.
---

<!-- Generated from .agents/skills/write-plan/SKILL.md by scripts/sync-agent-files.sh. Edit that file instead. -->

# Write a plan

Present the plan in this structure, then wait for the user to approve it or ask for changes. Don't start work before they approve.

## Plan: <short title>

**Goal:** One sentence describing what this plan delivers.

**Branch:** `feat/<feature-name>` or `fix/<description>`

**Stack:** Language, framework, key dependencies, and the exact test, lint and security commands.

**Tasks:**

| # | Task | Track |
|---|------|-------|
| 1 | ... | Full |
| 2 | ... | Light |

`Full` = tests first, then the implementation (Tester only for complex test design); `Light` = direct edit, no tests written (see the `feature-workflow` skill). A task that touches any Full item is Full; when unsure, choose Full.

**Done when:** Checkable criteria for the whole plan; the Reviewer checks them in the branch review.
- ...

**Files to create:**
- `<path>` — purpose

**Files to modify:**
- `<path>` — what changes

**Files to delete:** (each needs the user's explicit approval)
- `<path>` — why

**Test approach:** What the BDD scenarios will cover.

**Out of scope:** Anything explicitly not being done in this plan.

**Open questions:** Anything you need the user to decide.
