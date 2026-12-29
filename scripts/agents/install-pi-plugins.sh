#!/usr/bin/env bash
# pi-agent plugin installation.

set -uo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${script_dir}/lib.sh"
require pi

echo "Installing pi-agent plugins..."

run pi install git:github.com/DietrichGebert/ponytail
run pi install https://github.com/cathrynlavery/diagram-design

finish "Done! All pi-agent plugins installed."
