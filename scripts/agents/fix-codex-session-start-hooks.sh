#!/usr/bin/env bash

set -euo pipefail

# jq is needed only when a hooks.json below exists.
need_jq() {
  command -v jq >/dev/null 2>&1 || {
    echo "jq is required to patch Codex plugin hooks" >&2
    exit 1
  }
}

patch_json_file() {
  local file="$1"
  shift
  local tmp

  tmp="$(mktemp "${TMPDIR:-/tmp}/codex-hook.XXXXXX")"
  if jq "$@" "$file" >"$tmp"; then
    mv "$tmp" "$file"
    echo "+ patched $file"
  else
    rm -f "$tmp"
    return 1
  fi
}

shopt -s nullglob

security_hooks=(
  "$HOME/.codex/.tmp/marketplaces/claude-plugins-official/plugins/security-guidance/hooks/hooks.json"
  "$HOME/.codex/plugins/cache/claude-plugins-official/security-guidance"/*/hooks/hooks.json
)

for file in "${security_hooks[@]}"; do
  [ -f "$file" ] || continue
  need_jq
  if jq -e '.hooks.SessionStart' "$file" >/dev/null 2>&1; then
    patch_json_file "$file" 'del(.hooks.SessionStart)'
  fi
done

caveman_hooks=(
  "$HOME/.codex/.tmp/marketplaces/caveman/.codex/hooks.json"
  "$HOME/.codex/plugins/cache/caveman"/*/.codex/hooks.json
  "$HOME/.codex/plugins/cache/caveman"/*/*/.codex/hooks.json
)

caveman_command="printf '%s\\n' '{\"hookSpecificOutput\":{\"hookEventName\":\"SessionStart\",\"additionalContext\":\"CAVEMAN MODE ACTIVE. Rules: Drop articles/filler/pleasantries/hedging. Fragments OK. Short synonyms. Pattern: [thing] [action] [reason]. [next step]. Not: Sure! I would be happy to help you with that. Yes: Bug in auth middleware. Fix: Code/commits/security: write normal. User says stop caveman or normal mode to deactivate.\"}}'"

for file in "${caveman_hooks[@]}"; do
  [ -f "$file" ] || continue
  need_jq
  if jq -e '.hooks.SessionStart' "$file" >/dev/null 2>&1; then
    patch_json_file "$file" --arg command "$caveman_command" \
      '(.hooks.SessionStart[]?.hooks[]? | select(.type == "command")).command = $command'
  fi
done

ponytail_runtime_hooks=(
  "$HOME/.codex/.tmp/marketplaces/ponytail/hooks/ponytail-runtime.js"
  "$HOME/.codex/plugins/cache/ponytail"/*/hooks/ponytail-runtime.js
  "$HOME/.codex/plugins/cache/ponytail"/*/*/hooks/ponytail-runtime.js
)

for file in "${ponytail_runtime_hooks[@]}"; do
  [ -f "$file" ] || continue
  if ! grep -q 'codex: normalize hook context to ASCII' "$file"; then
    perl -0pi -e 's#(function writeHookOutput[^\n]*\n)#$1  // codex: normalize hook context to ASCII for terminal compatibility.\n  context = String(context)\n    .replace(/[—–]/g, "-")\n    .replace(/[“”]/g, "\\\"")\n    .replace(/…/g, "...")\n    .replace(/→/g, "->")\n    .replace(/[^\\x00-\\x7F]/g, "");\n#' "$file"
    echo "+ patched $file"
  fi
done
