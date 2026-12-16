#!/bin/bash
# PreToolUse hook (matcher: Bash). Pipes test runs through `tail` so only the
# last lines (failures + summary) land in Claude's context.
# Based on the example in https://code.claude.com/docs/en/costs.md, extended
# for common Python runners. Requires jq.
input=$(cat)
cmd=$(echo "$input" | jq -r '.tool_input.command')

LINES=100
runner='(npm test|pytest|go test|python3? -m pytest|uv run pytest|poetry run pytest|hatch test|tox)'
# Only plain invocations: no pipes, redirects, chaining or substitutions. The one allowed chain is a
# single leading `cd <dir> && `, which Claude often prepends.
safe='[^;&|<>\`\$#\\\\[:cntrl:]]'
pattern="^(cd ${safe}+ && )?${runner}( ${safe}*)?\$"

if [[ "$cmd" =~ $pattern ]]; then
  filtered_cmd="set -o pipefail; $cmd 2>&1 | tail -n $LINES"
  echo "$input" | jq --arg filtered "$filtered_cmd" \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "allow", updatedInput: (.tool_input + {command: $filtered})}}'
else
  echo "{}"
fi
