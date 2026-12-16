#!/bin/bash
# Checks which commands the hook rewrites. Exit code 1 if any case is wrong.
set -uo pipefail
HOOK="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/hooks/filter-test-output.sh"
fail=0

check() { # expected ("rewrite" or "unchanged"), command
  local want="$1" cmd="$2" out got
  out="$(jq -n --arg c "$cmd" '{tool_input:{command:$c}}' | bash "$HOOK")"
  if [[ "$(echo "$out" | jq -r '.hookSpecificOutput.updatedInput.command // empty')" == "set -o pipefail; $cmd 2>&1 | tail -n 100" ]]; then got=rewrite; else got=unchanged; fi
  if [[ "$want" == "rewrite" && "$got" == "rewrite" ]]; then
    [[ "$(echo "$out" | jq -r '.hookSpecificOutput.permissionDecision')" == "allow" ]] || { echo "FAIL (no allow): $cmd"; fail=1; }
  fi
  [[ "$got" == "$want" ]] && echo "ok   $want: $cmd" || { echo "FAIL expected $want, got $got: $cmd"; fail=1; }
}

for c in "pytest" "pytest -x -q" "python3 -m pytest" "python -m pytest tests/a.py" "uv run pytest" "poetry run pytest" \
         "tox" "npm test" "go test ./..." "cd /tmp/my-proj && pytest -x" 'cd "/tmp/my proj" && python3 -m pytest tests/a.py'; do
  check rewrite "$c"
done
for c in "ls" "pytest | cat" "pytest; ls" "pytest && rm -rf x" 'pytest $(x)' 'pytest `x`' "pytest > out.txt" "pytest # c" \
         "cd /a && cd /b && pytest" "cd /tmp; pytest" "cd /tmp && ls" "ls && pytest" 'cd $(x) && pytest' "echo pytest"; do
  check unchanged "$c"
done

# the exit code of a failing test run must survive the rewrite
rewritten="$(jq -n --arg c "false" '{tool_input:{command:$c}}' | bash "$HOOK" | jq -r '.hookSpecificOutput.updatedInput.command // empty')"
[[ -z "$rewritten" ]] || { echo "FAIL: 'false' must not be rewritten"; fail=1; }
bash -c 'set -o pipefail; false 2>&1 | tail -n 100'; [[ $? -eq 1 ]] && echo "ok   pipefail keeps exit code" || { echo "FAIL pipefail"; fail=1; }

exit $fail
