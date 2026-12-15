---
name: codebase-map
description: Create or refresh CODEMAP.md, a short map of an unfamiliar or large codebase, so later sessions read one file instead of exploring. Use when starting work in a project that has no CODEMAP.md, when the user asks for a codebase overview, or after a large refactor made the map stale.
---

# Codebase map

Goal: one file, `CODEMAP.md` in the project root, at most ~80 lines. Later sessions read it first and
open only the files it points to.

## Build it cheaply

1. Get the shape without reading files:
   - `git ls-files | sed 's|/[^/]*$||' | sort | uniq -c | sort -rn | head -40` (or `find . -type f -not -path '*/.*' | head -300` outside git)
   - `git ls-files | rg -i '(readme|pyproject|setup\.py|package\.json|cargo\.toml|go\.mod|makefile|dockerfile)$'`
2. Read only: the README (first ~80 lines), the build/dependency file, and the entry points it names.
3. For each top-level package, list public modules and their main classes/functions:
   - Python: `rg -n '^(class|def|async def) ' <pkg> | head -80`
   - With a language server plugin, prefer its symbol lookup over reading files.
4. If a part is too big to skim, send one subagent per part with the instruction
   "return at most 15 lines: purpose, key files, key symbols". Do not read those parts yourself.

## Write CODEMAP.md

Sections, terse, paths relative to the root:

- **Purpose** (1–2 lines)
- **Run / test / build** (exact commands)
- **Layout**: one line per directory or key file: `path` – what it does
- **Key flows**: 2–5 lines like `CLI main() → loader.parse() → engine.run() → report.write()`
- **Conventions & gotchas**: only what is not obvious from the code
- **Last updated**: date and git commit (`git rev-parse --short HEAD`)

No code listings, no prose paragraphs, no guesses. Mark unclear areas `(unverified)`.

## Refresh

If `CODEMAP.md` exists, compare its commit with `git log --oneline <commit>..HEAD --stat | head -60` and
update only the sections those changes touch.
