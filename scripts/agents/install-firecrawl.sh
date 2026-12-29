#!/usr/bin/env bash
# Install the Firecrawl CLI and agent skills.

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${script_dir}/lib.sh"
require npx

echo "Installing Firecrawl CLI and agent skills..."
npx -y firecrawl-cli@latest init --all --browser

# ~/.claude is a symlink into this repo, so the installer's relative skill links dangle.
for skill in "$HOME"/.agents/skills/firecrawl*; do
  link="$HOME/.claude/skills/${skill##*/}"
  if [[ -L "$link" && ! -e "$link" ]]; then
    ln -sfn "$skill" "$link"
  fi
done

echo "Done! Firecrawl is installed and authenticated."
