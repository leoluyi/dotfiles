#!/usr/bin/env bash
# Antigravity CLI plugin installation.

set -uo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${script_dir}/lib.sh"
require agy

echo "Installing Antigravity CLI plugins..."

run agy plugin install https://github.com/DietrichGebert/ponytail

finish "Done! All Antigravity CLI plugins installed."
