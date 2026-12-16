# Global rules (all projects)

## Token budget
This account has a small usage limit. Prefer the cheaper path whenever results are equal.

- Before exploring a project, read `CODEMAP.md` if it exists. If it does not and the project is
  unfamiliar or large, offer to run the `codebase-map` skill first.
- Read only what the task needs: search first (`rg -n`, scoped to a directory, `| head -50`), then read
  the matching range of a file, not the whole file. With a language server plugin, look symbols up
  through it instead of grepping.
- Do not re-read a file after editing it; trust the edit.
- Send long output to a file and search it (`cmd > /tmp/out.txt; rg PATTERN /tmp/out.txt`) instead of
  printing it. Never paste dumps, logs or generated code back into the reply.
- Delegate broad searches and log/doc reading to a subagent that returns a short summary.
- Run the narrowest test first; the full suite once at the end.
- Ask before refactors that touch more than ~5 files.
- Replies: what changed, test result, open questions. No recap of the code just written.

## Short chat replies
- Result first. No restating the question, no closing recap, no list of options you won't pursue.
- One recommendation instead of a survey of alternatives. Say a thing once.
- Keep the evidence (command, number, file:line) but drop the narration around it.

# Compact instructions
When compacting, keep: the current goal, changed files, failing tests and their errors, decisions made,
open questions. Drop: file contents already written, tool output, exploration that led nowhere.
