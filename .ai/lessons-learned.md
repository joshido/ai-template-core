# Lessons Learned

Shared by every tool (Claude Code, Antigravity CLI, Codex, Copilot): read it before starting a task. Add a lesson when a mistake repeats or a fix needed a non-obvious workaround; a one-off slip doesn't need one. A lesson that only applies to some files belongs in a scoped rule in `.claude/rules/` instead. Antigravity's `/learn` and a Codex retrospective ("what went wrong, and what rule would have prevented it?") can draft one. One line per lesson: `- <rule> — <why>`. Keep under 30 lines; merge or drop stale entries.

- Use POSIX classes like `[^[:space:]]` in awk, not `\S` — mawk/BSD awk do not support Perl escapes.
- Strip a trailing `\r` before parsing frontmatter and validate generated config (e.g. with `tomllib`) — a CRLF source silently produced invalid TOML.
- Match a generated-file marker by file type and position, not any line — a Markdown `#` heading looked like the TOML marker.
- Give each awk program its own variable names when sharing code between programs — a name reused as both scalar and array makes awk exit 2.
- Validate permission-like config strictly and fail closed — a malformed deny list (YAML list, quotes, case) silently kept write tools.
- Keep git commands out of permissions.allow — `Bash(git commit *)` also matches `--no-verify`, which skips the hooks.
- A copied folder (skills) has two sources of truth for what to copy: in --staged mode list files from the index, never the working tree.
- In GitHub Actions, never `npm install --global` — the runner cannot write to `/usr/local`; install with `--prefix "$HOME/..."` and append its `node_modules/.bin` to `$GITHUB_PATH`.
- When you add a commit-message check, make bots conform too (Dependabot `commit-message.prefix`) — otherwise their PRs fail it and cannot be amended.
- Re-running the sync after editing a source whose generated copy is already regenerated but uncommitted trips the hand-edit guard — run `git checkout HEAD -- <generated paths>`, then sync again.
- When adding a file under an ignored folder (`.codex/*`), add a `!` exception and a `git check-ignore` test — the new file was silently left out of git.
