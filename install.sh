#!/bin/bash
# Installs the token saver kit into a Claude Code config dir. Nothing is overwritten blindly:
#   - settings.json is backed up first, then merged (existing hooks.PreToolUse entries are kept)
#   - CLAUDE.md is backed up and appended to (once), never replaced
#   - values the kit changes in settings.json are listed before they are written
#
# Usage: ./install.sh [--no-model] [--help]
#   --no-model   keep your own model, effortLevel and maxEffortLevel (skip those three keys)
#
# Environment variables:
#   CLAUDE_CONFIG_DIR         target config dir           (default: ~/.claude)
#   TOKEN_SAVER_TOOLS_DIR     where the Ghidra scripts go (default: ~/tools/ghidra-scripts)
#
# Undo with ./uninstall.sh.
set -euo pipefail

skip_model=0
for arg in "$@"; do
  case "$arg" in
    --no-model) skip_model=1 ;;
    -h|--help) sed -n '2,13p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $arg (see --help)"; exit 2 ;;
  esac
done

KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
TOOLS_DIR="${TOKEN_SAVER_TOOLS_DIR:-$HOME/tools/ghidra-scripts}"
HOOK="$CONFIG_DIR/hooks/filter-test-output.sh"
stamp="$(date +%Y%m%d-%H%M%S)"
START='<!-- token-saver-kit:start -->'
END='<!-- token-saver-kit:end -->'

command -v jq >/dev/null || { echo "jq is required (macOS: brew install jq, Debian/Ubuntu: apt install jq)"; exit 1; }
echo "Claude Code: $(claude --version 2>/dev/null || echo 'not found on PATH')"
echo "Config dir:  $CONFIG_DIR"
echo "Tools dir:   $TOOLS_DIR"

mkdir -p "$CONFIG_DIR/hooks" "$CONFIG_DIR/skills" "$TOOLS_DIR"

# 1. Settings: snippet (optionally without the model keys), backup, report changes, merge
settings="$CONFIG_DIR/settings.json"
[[ -f "$settings" ]] || echo '{}' > "$settings"
jq empty "$settings" 2>/dev/null || { echo "$settings is not valid JSON, aborting"; exit 1; }

snippet="$(jq --arg cmd "$HOOK" --argjson skip "$skip_model" '
  (if $skip == 1 then del(.model, .effortLevel, .maxEffortLevel) else . end)
  | .hooks.PreToolUse[].hooks[].command = $cmd' "$KIT/settings-snippet.json")"

cp "$settings" "$settings.bak-$stamp"
echo "Backup:      $settings.bak-$stamp"

changes="$(jq -r --argjson b "$snippet" '
  . as $a
  | [ ($b | del(.hooks, .env) | to_entries[] | select($a[.key] != null and $a[.key] != .value)
        | "  \(.key): \($a[.key]) -> \(.value)"),
      ($b.env // {} | to_entries[] | select($a.env[.key] != null and $a.env[.key] != .value)
        | "  env.\(.key): \($a.env[.key]) -> \(.value)") ] | .[]' "$settings")"
if [[ -n "$changes" ]]; then
  echo "Existing values the kit replaces (use --no-model to keep model and effort):"
  echo "$changes"
fi

jq --argjson b "$snippet" --arg cmd "$HOOK" '
  . as $a
  | ($a * ($b | del(.hooks)))
  | .hooks.PreToolUse = ((($a.hooks.PreToolUse // [])
        | map(select(([.hooks[]?.command] | index($cmd)) == null))) + $b.hooks.PreToolUse)
' "$settings" > "$settings.new"
mv "$settings.new" "$settings"

# 2. Hook and skills
cp "$KIT/hooks/filter-test-output.sh" "$HOOK"
chmod +x "$HOOK"
cp -R "$KIT/skills/codebase-map" "$KIT/skills/reverse-engineering" "$CONFIG_DIR/skills/"

# 3. Ghidra scripts
cp "$KIT/ghidra/"* "$TOOLS_DIR/"
chmod +x "$TOOLS_DIR/ghidra-export.sh"
if [[ "$TOOLS_DIR" != "$HOME/tools/ghidra-scripts" ]]; then
  echo "Note: the reverse-engineering skill calls ~/tools/ghidra-scripts/ghidra-export.sh;"
  echo "      edit $CONFIG_DIR/skills/reverse-engineering/SKILL.md to point at $TOOLS_DIR."
fi

# 4. Global CLAUDE.md: append once, between markers so uninstall.sh can remove it
claude_md="$CONFIG_DIR/CLAUDE.md"
if [[ -f "$claude_md" ]] && { grep -qF "$START" "$claude_md" || grep -q '^# Global rules (all projects)' "$claude_md"; }; then
  echo "CLAUDE.md:   token rules already present, skipped"
else
  [[ -f "$claude_md" ]] && cp "$claude_md" "$claude_md.bak-$stamp"
  { [[ -s "$claude_md" ]] && echo; echo "$START"; cat "$KIT/global-CLAUDE.md"; echo "$END"; } >> "$claude_md"
  echo "CLAUDE.md:   token rules appended"
fi

echo
echo "Done. Start a new claude session and check: /hooks /skills /model /effort"
echo "Note: the hook auto-approves plain test commands (pytest, npm test, ...); see README."
