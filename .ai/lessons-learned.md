# Lessons Learned

Shared by every tool (Claude Code, Antigravity CLI, Codex, Copilot): read it before starting a task, and add to it after one. One line per lesson: `- <rule> — <why>`. Keep under 30 lines; merge or drop stale entries.

- In bats, assert negations with `run ! cmd`, never a bare `! cmd` mid-test — bash errexit ignores negated commands, so the assert never fails.
- Use POSIX classes like `[^[:space:]]` in awk, not `\S` — mawk/BSD awk do not support Perl escapes.
- A negative-path test can pass for the wrong reason while the code under test is missing; pair it with a positive assertion first.
- In bats, every `run` resets `$output`/`$stderr` — assert on a command's output before the next `run`.
- Strip a trailing `\r` before parsing frontmatter and validate generated config (e.g. with `tomllib`) — a CRLF source silently produced invalid TOML.
- Match a generated-file marker by file type and position, not any line — a Markdown `#` heading looked like the TOML marker.
- Give each awk program its own variable names when sharing code between programs — a name reused as both scalar and array makes awk exit 2.
- Validate permission-like config strictly and fail closed — a malformed deny list (YAML list, quotes, case) silently kept write tools.
- Keep git commands out of permissions.allow — `Bash(git commit *)` also matches `--no-verify`, which skips the hooks.
- A copied folder (skills) has two sources of truth for what to copy: in --staged mode list files from the index, never the working tree.
- In GitHub Actions, never `npm install --global` — the runner cannot write to `/usr/local`; install with `--prefix "$HOME/..."` and append its `node_modules/.bin` to `$GITHUB_PATH`.
- When you add a commit-message check, make bots conform too (Dependabot `commit-message.prefix`) — otherwise their PRs fail it and cannot be amended.
- In a doc test, anchor on the exact line (a numbered step, a bold marker), not the first line matching some words — a summary line that reused the words was matched instead.
- When folding a fix into an earlier commit, put new tests next to that commit's tests, not at the file end — appended tests conflict with later commits on autosquash.
- Re-running the sync after editing a source whose generated copy is already regenerated but uncommitted trips the hand-edit guard — run `git checkout HEAD -- <generated paths>`, then sync again.
