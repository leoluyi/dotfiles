#!/usr/bin/env bash
# Install shared skills, then the plugins of every agent CLI present on this machine.
# Firecrawl needs a browser login, so run install-firecrawl.sh separately.

set -uo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${script_dir}/lib.sh"

run "${script_dir}/install-agent-skills.sh"

# Run a plugin installer only if its CLI is installed.
install_plugins_if_present() {
  local cli="$1" installer="$2"
  if command -v "$cli" >/dev/null 2>&1; then
    run "${script_dir}/${installer}"
  else
    echo "Skipping ${installer}: ${cli} is not installed"
  fi
}

install_plugins_if_present claude install-claude-plugins.sh
install_plugins_if_present codex  install-codex-plugins.sh
install_plugins_if_present agy    install-antigravity-plugins.sh
install_plugins_if_present pi     install-pi-plugins.sh

finish "Done! Agent setup complete."
