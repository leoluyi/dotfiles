#!/usr/bin/env bash
# Install shared skills, then the plugins of every agent CLI present on this machine.
# Firecrawl needs a browser login, so run install-firecrawl.sh separately.

set -uo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${script_dir}/lib.sh"

run "${script_dir}/install-agent-skills.sh"

for entry in claude:claude codex:codex agy:antigravity pi:pi; do
  if command -v "${entry%%:*}" >/dev/null 2>&1; then
    run "${script_dir}/install-${entry#*:}-plugins.sh"
  else
    echo "Skipping ${entry#*:} plugins: ${entry%%:*} is not installed"
  fi
done

finish "Done! Agent setup complete."
