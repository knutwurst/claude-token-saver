#!/bin/bash
# Installs into a temporary config dir (never touches your real one), then uninstalls.
set -uo pipefail
KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export CLAUDE_CONFIG_DIR="$T/cfg" TOKEN_SAVER_TOOLS_DIR="$T/tools"
mkdir -p "$CLAUDE_CONFIG_DIR"
fail=0
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
S="$CLAUDE_CONFIG_DIR/settings.json"
HOOK="$CLAUDE_CONFIG_DIR/hooks/filter-test-output.sh"

echo '{"model":"opus","env":{"FOO":"bar"},"hooks":{"PreToolUse":[{"matcher":"Edit","hooks":[{"type":"command","command":"/x/y.sh"}]}]}}' > "$S"
printf '# My rules\nbe nice\n' > "$CLAUDE_CONFIG_DIR/CLAUDE.md"

"$KIT/install.sh" --no-model >"$T/out1" 2>&1
ok "--no-model keeps own model"            '[[ "$(jq -r .model "$S")" == opus ]]'
ok "--no-model skips effortLevel"          '[[ "$(jq -r .effortLevel "$S")" == null ]]'
ok "other env kept, kit env added"         '[[ "$(jq -r .env.FOO "$S")" == bar && "$(jq -r .env.CLAUDE_CODE_SUBAGENT_MODEL "$S")" == haiku ]]'
ok "foreign hook kept, kit hook added"     '[[ "$(jq "[.hooks.PreToolUse[].matcher]|sort|join(\",\")" -r "$S")" == "Bash,Edit" ]]'
ok "hook path is absolute and executable"  '[[ "$(jq -r ".hooks.PreToolUse[]|select(.matcher==\"Bash\")|.hooks[0].command" "$S")" == "$HOOK" && -x "$HOOK" ]]'
ok "skills and ghidra scripts copied"      '[[ -f "$CLAUDE_CONFIG_DIR/skills/codebase-map/SKILL.md" && -x "$TOKEN_SAVER_TOOLS_DIR/ghidra-export.sh" ]]'
ok "CLAUDE.md appended, original kept"     '[[ "$(grep -c "^# My rules" "$CLAUDE_CONFIG_DIR/CLAUDE.md")" == 1 && "$(grep -c "token-saver-kit:start" "$CLAUDE_CONFIG_DIR/CLAUDE.md")" == 1 ]]'

"$KIT/install.sh" >"$T/out2" 2>&1
ok "second run warns about model change"   'grep -q "  model: opus -> sonnet" "$T/out2"'
ok "second run sets sonnet"                '[[ "$(jq -r .model "$S")" == sonnet ]]'
ok "second run does not duplicate hook"    '[[ "$(jq "[.hooks.PreToolUse[]|select(.matcher==\"Bash\")]|length" "$S")" == 1 ]]'
ok "second run does not duplicate rules"   '[[ "$(grep -c "token-saver-kit:start" "$CLAUDE_CONFIG_DIR/CLAUDE.md")" == 1 ]]'
ok "backups were created"                  '[[ "$(ls "$CLAUDE_CONFIG_DIR" | grep -c "settings.json.bak-")" -ge 1 ]]'

"$KIT/uninstall.sh" >"$T/out3" 2>&1
ok "uninstall removes kit hook, keeps foreign" '[[ "$(jq "[.hooks.PreToolUse[].matcher]|join(\",\")" -r "$S")" == "Edit" ]]'
ok "uninstall removes kit env, keeps FOO"  '[[ "$(jq -r .env.FOO "$S")" == bar && "$(jq -r .env.CLAUDE_CODE_SUBAGENT_MODEL "$S")" == null ]]'
ok "uninstall removes model it set"        '[[ "$(jq -r .model "$S")" == null ]]'
ok "uninstall removes files"               '[[ ! -e "$HOOK" && ! -e "$CLAUDE_CONFIG_DIR/skills/codebase-map" ]]'
ok "uninstall removes rules, keeps own"    '[[ "$(grep -c "^# My rules" "$CLAUDE_CONFIG_DIR/CLAUDE.md")" == 1 && "$(grep -c "token-saver-kit" "$CLAUDE_CONFIG_DIR/CLAUDE.md")" == 0 ]]'

exit $fail
