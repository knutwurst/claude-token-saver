#!/bin/bash
# Installs the token saver kit into a Claude Code config dir. Nothing is overwritten blindly:
#   - settings.json is backed up first, then merged (existing hooks.PreToolUse entries are kept)
#   - CLAUDE.md is appended to (once), never replaced
# Usage: ./install.sh
# Configuration (environment variables):
#   CLAUDE_CONFIG_DIR         target config dir          (default: ~/.claude)
#   TOKEN_SAVER_TOOLS_DIR     where the Ghidra scripts go (default: ~/tools/ghidra-scripts)
set -euo pipefail

KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
TOOLS_DIR="${TOKEN_SAVER_TOOLS_DIR:-$HOME/tools/ghidra-scripts}"
HOOK="$CONFIG_DIR/hooks/filter-test-output.sh"
stamp="$(date +%Y%m%d-%H%M%S)"

command -v jq >/dev/null || { echo "jq is required (brew install jq)"; exit 1; }
echo "Claude Code: $(claude --version 2>/dev/null || echo 'not found on PATH')"
echo "Config dir:  $CONFIG_DIR"
echo "Tools dir:   $TOOLS_DIR"

mkdir -p "$CONFIG_DIR/hooks" "$CONFIG_DIR/skills" "$TOOLS_DIR"

# 1. Settings: backup, then merge
settings="$CONFIG_DIR/settings.json"
[[ -f "$settings" ]] || echo '{}' > "$settings"
cp "$settings" "$settings.bak-$stamp"
echo "Backup:      $settings.bak-$stamp"
jq -s --arg cmd "$HOOK" '
  .[0] as $a
  | (.[1] | .hooks.PreToolUse[].hooks[].command = $cmd) as $b
  | ($a * ($b | del(.hooks)))
  | .hooks.PreToolUse = ((($a.hooks.PreToolUse // [])
        | map(select(([.hooks[]?.command] | index($cmd)) == null))) + $b.hooks.PreToolUse)
' "$settings" "$KIT/settings-snippet.json" > "$settings.new"
mv "$settings.new" "$settings"

# 2. Hook and skills
cp "$KIT/hooks/filter-test-output.sh" "$HOOK"
chmod +x "$HOOK"
cp -R "$KIT/skills/codebase-map" "$KIT/skills/reverse-engineering" "$CONFIG_DIR/skills/"

# 3. Ghidra scripts
cp "$KIT/ghidra/"* "$TOOLS_DIR/"
chmod +x "$TOOLS_DIR/ghidra-export.sh"

# 4. Global CLAUDE.md: append once
claude_md="$CONFIG_DIR/CLAUDE.md"
if [[ -f "$claude_md" ]] && grep -q '^# Global rules (all projects)' "$claude_md"; then
  echo "CLAUDE.md:   token rules already present, skipped"
else
  [[ -f "$claude_md" ]] && cp "$claude_md" "$claude_md.bak-$stamp"
  { [[ -s "$claude_md" ]] && echo; cat "$KIT/global-CLAUDE.md"; } >> "$claude_md"
  echo "CLAUDE.md:   token rules appended"
fi

echo "Done. In a claude session check: /hooks /skills /model /effort"
