#!/bin/bash
# Removes what install.sh added. It does not restore old values: model, effortLevel and similar keys
# are only removed when they still equal the kit's value; if install.sh replaced a value of yours,
# restore it from the settings.json.bak-* backup it made.
#
# Usage: ./uninstall.sh
# Environment variables: CLAUDE_CONFIG_DIR (default ~/.claude), TOKEN_SAVER_TOOLS_DIR (default ~/tools/ghidra-scripts)
set -euo pipefail

KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
TOOLS_DIR="${TOKEN_SAVER_TOOLS_DIR:-$HOME/tools/ghidra-scripts}"
HOOK="$CONFIG_DIR/hooks/filter-test-output.sh"
stamp="$(date +%Y%m%d-%H%M%S)"
START='<!-- token-saver-kit:start -->'
END='<!-- token-saver-kit:end -->'

command -v jq >/dev/null || { echo "jq is required"; exit 1; }
echo "Config dir: $CONFIG_DIR"

# 1. Settings: drop the hook entry and every key that still has the kit's value
settings="$CONFIG_DIR/settings.json"
if [[ -f "$settings" ]]; then
  jq empty "$settings" 2>/dev/null || { echo "$settings is not valid JSON, aborting"; exit 1; }
  cp "$settings" "$settings.bak-$stamp"
  echo "Backup:     $settings.bak-$stamp"
  jq --slurpfile s "$KIT/settings-snippet.json" --arg cmd "$HOOK" '
    ($s[0] | del(.hooks, .env)) as $top
    | ($s[0].env // {}) as $env
    | reduce ($top | keys[]) as $k (.; if .[$k] == $top[$k] then del(.[$k]) else . end)
    | reduce ($env | keys[]) as $k (.; if .env[$k]? == $env[$k] then del(.env[$k]) else . end)
    | if .env == {} then del(.env) else . end
    | if .hooks.PreToolUse then
        .hooks.PreToolUse |= map(select(([.hooks[]?.command] | index($cmd)) == null))
      else . end
    | if .hooks.PreToolUse == [] then del(.hooks.PreToolUse) else . end
    | if .hooks == {} then del(.hooks) else . end
  ' "$settings" > "$settings.new"
  mv "$settings.new" "$settings"
  echo "Settings:   kit entries removed"
fi

# 2. Files
rm -f "$HOOK"
rmdir "$CONFIG_DIR/hooks" 2>/dev/null || true
rm -rf "$CONFIG_DIR/skills/codebase-map" "$CONFIG_DIR/skills/reverse-engineering"
rmdir "$CONFIG_DIR/skills" 2>/dev/null || true
rm -f "$TOOLS_DIR/ghidra-export.sh" "$TOOLS_DIR/ExportForClaude.java"
rmdir "$TOOLS_DIR" 2>/dev/null || true
echo "Files:      hook, skills and Ghidra scripts removed"

# 3. CLAUDE.md: remove the marked block; for installs from before the markers, remove the exact tail
claude_md="$CONFIG_DIR/CLAUDE.md"
if [[ -f "$claude_md" ]]; then
  if grep -qF "$START" "$claude_md"; then
    cp "$claude_md" "$claude_md.bak-$stamp"
    awk -v s="$START" -v e="$END" '$0==s{skip=1} !skip{print} $0==e{skip=0}' "$claude_md" > "$claude_md.new"
    mv "$claude_md.new" "$claude_md"
    echo "CLAUDE.md:  token rules removed"
  else
    n=$(wc -l < "$KIT/global-CLAUDE.md")
    if tail -n "$n" "$claude_md" | cmp -s - "$KIT/global-CLAUDE.md"; then
      cp "$claude_md" "$claude_md.bak-$stamp"
      keep=$(( $(wc -l < "$claude_md") - n ))
      # install.sh put one blank separator line in front of the block
      [[ $keep -gt 0 && -z "$(sed -n "${keep}p" "$claude_md")" ]] && keep=$((keep - 1))
      head -n "$keep" "$claude_md" > "$claude_md.new"
      mv "$claude_md.new" "$claude_md"
      echo "CLAUDE.md:  token rules removed (legacy install without markers)"
    else
      echo "CLAUDE.md:  no kit block found, left untouched"
    fi
  fi
fi
echo "Done."
