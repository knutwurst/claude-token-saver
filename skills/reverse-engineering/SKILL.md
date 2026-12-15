---
name: reverse-engineering
description: Token-lean workflow for analysing binaries, packed Python apps (PyInstaller, .pyc), Electron/JS bundles and unknown file formats. Use when the user asks to reverse engineer, decompile, unpack, or find out how a program or file works.
---

# Reverse engineering on a token budget

Only analyse software the user owns or is allowed to analyse.

## Ground rules

- **Never print a dump into the conversation.** Every listing (strings, disassembly, decompiled code,
  extracted files) goes to a file under `re/`, then search it with `rg` and read only matching ranges.
- Long lines (minified JS, base64, packed data) kill context. Search with context windows instead of
  whole lines: `rg -o '.{0,80}PATTERN.{0,80}' file | head -20`.
- Keep findings in `re/NOTES.md` (addresses, function names, offsets, conclusions). It survives `/clear`;
  start every new session by reading it.
- One question at a time: name the function, string or behaviour you are after before running a tool.

## 1. Triage (cheap, always first)

```bash
mkdir -p re
file TARGET; ls -l TARGET
strings -n 8 TARGET > re/strings.txt; wc -l re/strings.txt
rg -i -m 20 'pyinstaller|_MEIPASS|python3[0-9.]*|nuitka|electron|app\.asar|go\.buildid|rustc' re/strings.txt
```

The hits pick the branch below. Imports of a Mach-O or ELF binary: `nm -u TARGET | head -60`.

## 2a. PyInstaller / Python

```bash
python pyinstxtractor.py TARGET        # same Python minor version as the build, see triage strings
ls TARGET_extracted | head -50         # find the entry script (no extension or .pyc) and the PYZ dir
pycdc TARGET_extracted/ENTRY.pyc > re/entry.py 2> re/entry.err
```

- Decompile only modules the entry point or the question leads to; app modules, not the bundled stdlib or
  third-party libraries (recognise them by package name and skip them).
- If `pycdc` fails on newer bytecode, use `pycdas` (disassembler) for that one function and read it in ranges.
- Nuitka builds are native code, not bytecode: treat them as 2b.

## 2b. Native binaries (ELF, Mach-O, PE)

Use Ghidra headless through the export script. It analyses and decompiles locally (costs no tokens) and
writes files; you only search and read ranges of them.

```bash
~/tools/ghidra-scripts/ghidra-export.sh TARGET            # first run: import + analysis + export, prints 2 summary lines
~/tools/ghidra-scripts/ghidra-export.sh TARGET 'REGEX'    # later: reuse the project, decompile only matching functions
```

Output in `re/ghidra/`:
- `functions.tsv`: address, name, size, number of callers
- `strings.tsv`: address, functions that reference it, value
- `decomp/<name>@<address>.c`: one file per function

Workflow: string → user → code.
1. `rg -i 'license|password|http|error text you saw' re/ghidra/strings.tsv | head -20`
2. The `used_by` column names the functions; open `re/ghidra/decomp/<name>@*.c`, read only that file.
3. Callers/callees: `rg -l 'FUN_100004a2c' re/ghidra/decomp | head` instead of opening more files.
4. Large functions: read in ranges; note findings in `re/NOTES.md`.

Notes:
- The full Ghidra log is in `re/ghidra.log`; read it only when the script fails (it prints the last 20 lines then).
- Stripped binaries have no `main`; on macOS the entry point is called `entry`, others `FUN_<address>`.
- On a huge binary, run the first export with a regex (e.g. `'^(entry|main)$'`) and widen it later; the
  function list and strings are always written in full.
- GhidraMCP is an alternative for interactive work, but every MCP answer lands in the context; prefer the
  file export.

## 2c. Electron / JS bundles

```bash
npx @electron/asar extract resources/app.asar re/app
rg -l 'PATTERN' re/app | head -20
```

Do not pretty-print whole bundles into the chat; format a single file to disk if needed and read ranges.

## 2d. Unknown file formats

`xxd -l 256 FILE` for the header only; compare 2–3 samples with `cmp -l a b | head -40`; write the
inferred layout into `re/NOTES.md` as a table before writing a parser.

## Report

Answer with the finding, the evidence (file:offset, function, address) and the command that shows it.
No reproduced dumps.
