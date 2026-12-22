#!/usr/bin/env bash
# Claude Code plugin marketplace + plugin installation and update.

set -uo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

declare -p FAILURES &>/dev/null || FAILURES=()

if ! declare -f run &>/dev/null; then
  run() {
    echo "+ $*"
    if ! "$@"; then
      FAILURES+=("$*")
    fi
  }
fi

echo "Installing Claude Code plugins..."

# Remove orphan marketplaces (no enabled plugins, just wasting disk)
for orphan in claude-code-skills worktrunk shyuan-marketplace fullstack-dev-skills everything-claude-code; do
  claude plugin marketplace remove "$orphan" 2>/dev/null || true
done

# Add marketplaces
run claude plugin marketplace add anthropics/claude-plugins-official
run claude plugin marketplace add anthropics/knowledge-work-plugins
run claude plugin marketplace add anthropics/skills
run claude plugin marketplace add yvictor/skills
run claude plugin marketplace add jarrodwatts/claude-hud
run claude plugin marketplace add multica-ai/andrej-karpathy-skills
run claude plugin marketplace add JuliusBrussee/caveman
run claude plugin marketplace add openai/codex-plugin-cc
run claude plugin marketplace add DietrichGebert/ponytail
run claude plugin marketplace add upstash/context7
run claude plugin marketplace add cathrynlavery/diagram-design
run claude plugin marketplace add typesafe-ai/skills
# run claude plugin marketplace add affaan-m/everything-claude-code  # ECC uninstalled 2026-08-11

# Refresh every marketplace catalog so `plugin update` sees the latest versions
run claude plugin marketplace update

# Install (no-op when present) then update to latest; updates apply on next Claude Code restart
# ecc@everything-claude-code uninstalled 2026-08-11
plugins=(
  superpowers@claude-plugins-official
  security-guidance@claude-plugins-official
  document-skills@anthropic-agent-skills
  engineering@knowledge-work-plugins
  claude-hud@claude-hud
  andrej-karpathy-skills@karpathy-skills
  caveman@caveman
  codex@openai-codex
  ponytail@ponytail
  dev-workflow@yvictor-skills
  context7@context7-marketplace
  diagram-design@diagram-design
  typesafe@typesafe-ai
)
for plugin in "${plugins[@]}"; do
  run claude plugin install "$plugin"
  run claude plugin update "$plugin"
done

# After install/update: a fresh superpowers version ships its SessionStart hook again
for hj in ~/.claude/plugins/cache/claude-plugins-official/superpowers/*/hooks/hooks.json; do
  [ -f "$hj" ] || continue
  if command -v jq >/dev/null 2>&1; then
    tmp="$(mktemp)" && jq 'del(.hooks.SessionStart)' "$hj" >"$tmp" && mv "$tmp" "$hj"
  else
    printf '{\n  "hooks": {}\n}\n' >"$hj"
  fi
  echo "+ neutralized superpowers SessionStart hook: $hj"
done

claude mcp get playwright &>/dev/null || run claude mcp add -s user playwright npx @playwright/mcp@latest
# `install` also initializes cwd as a workspace (.playwright/, .claude/skills/); run it in a throwaway dir
if pw_tmp="$(mktemp -d)" && pushd "$pw_tmp" >/dev/null; then
  run npx -y @playwright/cli@latest install --skills --global
  popd >/dev/null || true
  rm -rf "$pw_tmp"
else
  FAILURES+=("npx -y @playwright/cli@latest install --skills --global (no temp dir)")
fi
run "${script_dir}/install-claude-settings.sh"
run "${script_dir}/sync-claude-statusline.sh"

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  if [[ ${#FAILURES[@]} -gt 0 ]]; then
    echo ""
    echo "WARNING: ${#FAILURES[@]} command(s) failed:"
    for cmd in "${FAILURES[@]}"; do
      echo "  - $cmd"
    done
    exit 1
  fi
  echo "Done! All plugins installed."
fi
