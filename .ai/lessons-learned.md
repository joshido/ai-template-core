# Lessons Learned

Read before starting any task. One line per lesson: `- <rule> — <why>`. Keep under 30 lines; merge or drop stale entries.

- In bats, assert negations with `run ! cmd`, never a bare `! cmd` mid-test — bash errexit ignores negated commands, so the assert never fails.
- Use POSIX classes like `[^[:space:]]` in awk, not `\S` — mawk/BSD awk do not support Perl escapes.
