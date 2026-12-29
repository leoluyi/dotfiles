#!/usr/bin/env bash
# CLI agent (Claude Code, Codex) skill installation script.
# Generated: 2026-03-10

set -uo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${script_dir}/lib.sh"
require npx npm

run npx skills@latest add mattpocock/skills -g -y --all
# mattpocock ships obsidian-vault pinned to their own vault path; drop it so our
# forked version (in leoluyi/skills) installs cleanly instead of being skipped as
# a name conflict. Order matters: remove AFTER mattpocock's --all, BEFORE leoluyi.
npx skills@latest remove obsidian-vault -g -y 2>/dev/null || true
run npx skills@latest add leoluyi/skills -g -y
# Official Anthropic writing skill: brainstorm -> curate -> draft -> polish, section by section
run npx skills@latest add anthropics/skills -g -y -s doc-coauthoring
# Official Anthropic skill: generate/apply cohesive visual themes across a project
run npx skills@latest add anthropics/skills -g -y -s theme-factory
# caveman is also a Claude Code plugin (install-claude-plugins.sh); this line targets Codex CLI
run npx skills@latest add JuliusBrussee/caveman -g -a codex -y
run npx skills@latest add sunbigfly/ppt-agent-skills -g -y
run npx skills update -g -y

# Playwright CLI + shared skill (~/.agents/skills); per-agent MCP setup lives in install-{claude,codex}-plugins.sh
run npm install -g @playwright/cli@latest
# `install` also initializes cwd as a workspace (.playwright/, .claude/skills/); run it in a throwaway dir
if pw_tmp="$(mktemp -d)" && pushd "$pw_tmp" >/dev/null; then
  run playwright-cli install --skills=agents --global
  popd >/dev/null || true
  rm -rf "$pw_tmp"
else
  FAILURES+=("playwright-cli install --skills=agents --global (no temp dir)")
fi
# Prewarm browsers for `npx playwright test --ui`; only matches projects on latest Playwright
run npx -y playwright@latest install chromium

# Claude-style SessionStart hooks do not all emit the single JSON object Codex
# expects. Patch the installed Codex copies after plugin updates.
run "${script_dir}/fix-codex-session-start-hooks.sh"


# --- ykdojo/claude-code-tips quick setup (Tip 45) ---
# Installs cc-safe, configures MCP lazy-load, permissions, attribution, etc.
# Default skips: 3 (status-line), 4 (auto-updates), 9 (aliases), 10 (fork-shortcut)
read -r -p "Run ykdojo/claude-code-tips setup script? [y/N]: " run_tips_setup
if [[ "$run_tips_setup" =~ ^[Yy]$ ]]; then
  echo "Running setup with skip: 3 4 8 9 10..."
  if ! echo "1 2 3 8 9 10" | bash <(curl -s https://raw.githubusercontent.com/ykdojo/claude-code-tips/main/scripts/setup.sh); then
    FAILURES+=("ykdojo/claude-code-tips setup script")
  fi
fi

finish "Done! Agent skills installed."
