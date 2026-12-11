---
trigger: glob
globs: "test/**/*.bats, test/test_helper.bash"
description: "Conventions for writing bats tests in this repository."
---

<!-- Generated from .claude/rules/bats-tests.md by scripts/sync-agent-files.sh. Edit that file instead. -->

# Bats tests

- Assert a negation with `run ! cmd`, never a bare `! cmd` in the middle of a test: bash errexit ignores negated commands, so the assert never fails.
- Every `run` resets `$output` and `$stderr`. Assert on a command's output before the next `run`.
- Pair a negative-path test with a positive assertion first; otherwise it can pass for the wrong reason while the code under test is missing.
- In a doc test, anchor on the exact line (a numbered step, a bold marker), not the first line matching some words: a summary line that reused the words was matched instead.
- Stub external tools (git, gh, node) through PATH: put a fake executable in a temp directory and prepend it to `PATH` for the command under test.
- When folding a fix into an earlier commit, put its new tests next to that commit's tests, not at the file end: appended tests conflict with later commits on autosquash.
