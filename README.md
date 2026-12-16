# Token saver kit for Claude Code (Pro plan)

Settings, a hook, two skills and CLAUDE.md files that cut token use: small Python projects, large
codebases and reverse engineering.
Works with any Claude Code config dir: `~/.claude` by default, or whatever `CLAUDE_CONFIG_DIR` points to.

## Contents

| File | Goes to | Purpose |
|---|---|---|
| `settings-snippet.json` | `<config dir>/settings.json` (merge) | Cheaper model and effort, output caps, background extras off, hook |
| `hooks/filter-test-output.sh` | `<config dir>/hooks/` | Plain test runs (`pytest`, `uv run pytest`, `tox`, …) only return their last 100 lines, also with a single leading `cd <dir> && `. Other chains, pipes and redirects are left alone. The hook also returns `permissionDecision: "allow"` for these commands, because in auto mode an `updatedInput` without it can be dropped. |
| `global-CLAUDE.md` | `<config dir>/CLAUDE.md` | Token rules for every project, plus `# Compact instructions` |
| `CLAUDE.md.template` | project root as `CLAUDE.md` | Project facts only (commands, project rules) |
| `skills/codebase-map/` | `<config dir>/skills/` | Builds `CODEMAP.md` once, so later sessions don't re-explore |
| `skills/reverse-engineering/` | `<config dir>/skills/` | Dump-to-file workflow for binaries, PyInstaller/.pyc, Electron, unknown formats |
| `ghidra/` | `~/tools/ghidra-scripts/` | Ghidra headless export: functions, strings with xrefs, decompiled C as files |

## Settings

| Key | Value | Effect |
|---|---|---|
| `model` | `sonnet` | Default model. Switch to Opus with `/model` only for hard tasks. |
| `effortLevel` | `medium` | Less thinking per request (`low`, `medium`, `high`, `xhigh`). |
| `maxEffortLevel` | `high` | Caps any higher effort, e.g. a model default after switching to Opus. |
| `bashOutputMaxChars` | `12000` | Command output Claude gets inline (default 30000, range 4000–128000). The rest is saved to a file Claude can search. |
| `env.CLAUDE_CODE_FILE_READ_MAX_OUTPUT_TOKENS` | `12000` | Larger files must be read in ranges instead of whole (default 25000). |
| `env.MAX_MCP_OUTPUT_TOKENS` | `10000` | Cap per MCP answer, e.g. Ghidra decompiles (default 25000). |
| `env.CLAUDE_CODE_SUBAGENT_MODEL` | `haiku` | Subagents (search, exploration) run on Haiku. |
| `env.CLAUDE_CODE_SUBAGENT_EFFORT` | `low` | Subagents think less. |
| `promptSuggestionEnabled` | `false` | No extra request after each answer. |
| `awaySummaryEnabled` | `false` | No session recap after 5+ minutes away. |
| `idleCompaction` | `false` | No compaction while idle. |

If 12000 turns out too tight (Claude keeps re-reading the overflow file), raise both caps to 20000.

Optional, stronger: `"alwaysThinkingEnabled": false` turns extended thinking off. Cheaper, but worse on
tricky bugs and on reverse engineering.

Evidence: all keys and env vars, with defaults and ranges, appear in the settings schema and env var list
of Claude Code 2.1.323. `CLAUDE_CODE_SUBAGENT_EFFORT` needs 2.1.315 or later according to the docs. Check
your version with `claude --version`.

## Install

Requires `jq` (`brew install jq`).

1. Run the installer from this folder:

   ```bash
   ./install.sh
   ```

   Defaults: config dir `~/.claude`, Ghidra scripts in `~/tools/ghidra-scripts`. Override with
   environment variables:

   ```bash
   CLAUDE_CONFIG_DIR=/path/to/config TOKEN_SAVER_TOOLS_DIR=/path/to/scripts ./install.sh
   ```

   The script backs up `settings.json` (`settings.json.bak-<timestamp>`) and `CLAUDE.md`, merges the
   settings (existing `hooks.PreToolUse` entries are kept, snippet values win on conflicting keys), appends
   the global rules to `CLAUDE.md` once, copies the hook and skills, and writes the absolute hook path into
   `settings.json`. If you change `TOKEN_SAVER_TOOLS_DIR`, adjust the script path in
   `skills/reverse-engineering/SKILL.md`.

2. Manual alternative: copy the files listed under Contents by hand and merge `settings-snippet.json`
   yourself (replace the hook path in it with the absolute path of your copy).

3. Language servers (symbol lookup instead of grep + reading files, type errors after each edit).
   Binary first, then the plugin inside a `claude` session:

   | Language | Binary | Plugin |
   |---|---|---|
   | Python | `npm install -g pyright` | `/plugin install pyright-lsp@claude-plugins-official` |
   | TypeScript/JS | `npm install -g typescript-language-server typescript` | `/plugin install typescript-lsp@claude-plugins-official` |
   | Go | `gopls` (`go install`) | `gopls-lsp@claude-plugins-official` |
   | Rust | `rust-analyzer` (rustup component) | `rust-analyzer-lsp@claude-plugins-official` |
   | C/C++ | `clangd` | `clangd-lsp@claude-plugins-official` |

   Also available: C#, Java, Kotlin, Lua, PHP, Ruby, Swift (see the code intelligence docs).
   Install only the languages you use; each enabled plugin adds context.

4. Per project: copy `CLAUDE.md.template` to the root as `CLAUDE.md`, fill it in, and for larger projects
   ask Claude once to "run codebase-map".

5. Turn off plugins and MCP servers you don't use (`/plugin`, `/mcp`).

## Reverse engineering tools (optional)

Install what the target needs; the skill works with any subset.

| Tool | For | Install |
|---|---|---|
| pyinstxtractor | Unpack PyInstaller executables | single script from github.com/extremecoders-re/pyinstxtractor |
| pycdc / pycdas | Decompile / disassemble `.pyc` | build from github.com/zrax/pycdc (CMake) |
| Ghidra 12.2 + `ghidra/ghidra-export.sh` | Native binaries (Mach-O, ELF, PE), Nuitka builds | download from ghidra-sre.org; default path `~/tools/ghidra_12.2_PUBLIC`, otherwise `export GHIDRA_HOME=...` |
| GhidraMCP | Interactive Ghidra via MCP (optional) | github.com/LaurieWired/GhidraMCP; its README names Ghidra 12.1.4, compatibility with 12.2 unchecked |
| @electron/asar | Unpack Electron apps | `npx @electron/asar extract app.asar out` |

Register MCP servers such as GhidraMCP per project (`claude mcp add` inside that project, scope local),
not globally, so other projects don't carry them.

## Verify

- `/hooks` lists the Bash hook under PreToolUse.
- `/skills` lists `codebase-map` and `reverse-engineering`.
- `/model` shows Sonnet, `/effort` medium.
- `/context` at session start: CLAUDE.md, skills and MCP servers should be small.
- After a few days, `/usage` (press `w` for 7 days) shows where the rest goes and suggests fixes.

## Habits that matter as much as the settings

- `/clear` between unrelated tasks (free). `/compact` costs a request.
- Name files and functions in the prompt instead of "improve the code".
- Plan mode (Shift+Tab) before larger changes; Esc early when it goes the wrong way.
- Reverse engineering: one question per session, findings in `re/NOTES.md`, then `/clear`.

## Not tested

- `ghidra-export.sh` was tested with Ghidra 12.2 and OpenJDK 27 on a small arm64 Mach-O (first run ~10 s,
  rerun with filter ~5 s). Not tested: ELF/PE, fat binaries, large targets (expect minutes of analysis).
- pyinstxtractor and pycdc are not installed on the build machine; those commands are untested.
- The skill folder `<config dir>/skills/` assumes that `CLAUDE_CONFIG_DIR` moves user skills
  the same way it moves settings. If `/skills` does not list them, put them in a project's
  `.claude/skills/` instead.

Sources: https://code.claude.com/docs/en/costs.md, https://code.claude.com/docs/en/plugins/code-intelligence.md,
https://code.claude.com/docs/en/env-vars.md, https://code.claude.com/docs/en/settings-reference.md
