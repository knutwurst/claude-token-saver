#!/bin/bash
# Run Ghidra headless on TARGET and export functions, strings and decompiled C to files.
# Usage: ghidra-export.sh TARGET [FUNCTION_NAME_REGEX]
#   First run imports and analyses (slow); later runs reuse the project (-noanalysis).
#   Output: ./re/ghidra/{functions.tsv,strings.tsv,decomp/*.c}; full Ghidra log: ./re/ghidra.log
set -euo pipefail

# Ghidra install dir: $GHIDRA_HOME, else the newest match in the usual places.
find_ghidra() {
  local d
  for d in "$HOME"/tools/ghidra_*_PUBLIC /opt/homebrew/opt/ghidra/libexec /usr/local/opt/ghidra/libexec \
           /opt/ghidra* /usr/local/ghidra* /Applications/ghidra*; do
    if [[ -x "$d/support/analyzeHeadless" ]]; then echo "$d"; fi
  done | sort -V | tail -n 1
}
GHIDRA_HOME="${GHIDRA_HOME:-$(find_ghidra)}"
if [[ -z "$GHIDRA_HOME" || ! -x "$GHIDRA_HOME/support/analyzeHeadless" ]]; then
  echo "Ghidra not found. Install it (https://ghidra-sre.org) and set GHIDRA_HOME to its folder." >&2
  exit 1
fi
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

target="${1:?usage: ghidra-export.sh TARGET [FUNCTION_NAME_REGEX]}"
regex="${2:-}"
name="$(basename "$target")"
proj_dir="$PWD/re/ghidra-proj"
out="$PWD/re/ghidra"
log="$PWD/re/ghidra.log"
mkdir -p "$proj_dir" "$out"

script_args=("$out")
[[ -n "$regex" ]] && script_args+=("$regex")

if [[ -d "$proj_dir/$name.rep" ]]; then
  mode=(-process "$name" -noanalysis)
else
  mode=(-import "$target")
fi

"$GHIDRA_HOME/support/analyzeHeadless" "$proj_dir" "$name" "${mode[@]}" \
  -scriptPath "$SCRIPT_DIR" -postScript ExportForClaude.java "${script_args[@]}" \
  > "$log" 2>&1 || { echo "Ghidra failed, see $log:"; tail -n 20 "$log"; exit 1; }

grep -h 'ExportForClaude:' "$log" | sed 's/^.*ExportForClaude:/ExportForClaude:/' | tail -n 1
echo "functions: $(($(wc -l < "$out/functions.tsv") - 1))  strings: $(($(wc -l < "$out/strings.tsv") - 1))  decompiled files: $(ls "$out/decomp" | wc -l | tr -d ' ')"
