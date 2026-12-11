# Code review guidelines

Shared by the Reviewer agent and Codex `/review`.

- Check the change against the plan's Done when: no gaps, no extras.
- Check correctness and edge cases: logic errors, empty or malformed input, error paths, unnecessary complexity, focused scope, project conventions.
- Check that tests pass for the right reason: they fail without the change, and mocks and expectations match the documented structure of external APIs, including nested properties.
- Check security: injection, improper input handling, insecure defaults.
- Skip style unless it breaks a project standard.

## Findings

Report each finding as `file:line`, severity, and a concrete failure scenario (the input or state, and the wrong result). Only flag real issues. When there is nothing to report, say the change is clean.
