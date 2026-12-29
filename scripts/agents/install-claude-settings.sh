#!/usr/bin/env bash
# Merge tracked Claude Code defaults into the machine-local user settings.

set -euo pipefail
umask 077

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
template="${script_dir}/../../common_dotfiles/.claude/settings.template.json"
claude_dir="${HOME}/.claude"
target="${claude_dir}/settings.json"

command -v jq >/dev/null || {
  echo "error: jq is required" >&2
  exit 1
}

[[ -f "${template}" ]] || {
  echo "error: missing Claude settings template: ${template}" >&2
  exit 1
}

mkdir -p "${claude_dir}"

if [[ -L "${target}" ]]; then
  echo "error: refusing to merge into symlinked Claude settings: ${target}" >&2
  exit 1
fi

tmp="$(mktemp "${claude_dir}/settings.json.tmp.XXXXXX")"
trap 'rm -f "${tmp}"' EXIT

if [[ -f "${target}" ]]; then
  # Template only fills missing keys; machine-local values win (.[0] = target, .[1] = template).
  # `*` replaces arrays, so union permissions.allow to keep both sides' rules.
  # Exception: template wins per key in skillOverrides, so toggling a skill there reaches every machine.
  # hooks: union each event's matcher list, so template hooks survive machine-local hooks on the same event.
  jq -S -s '
    ((.[0].permissions.allow // []) + (.[1].permissions.allow // []) | unique) as $allow
    | .[1].skillOverrides as $tpl_skills
    | (.[0].hooks // {}) as $local_hooks
    | (.[1].hooks // {}) as $tpl_hooks
    | .[1] * .[0]
    | if ($tpl_hooks == {}) then . else .hooks = (reduce (($local_hooks + $tpl_hooks) | keys[]) as $e
        ($local_hooks; .[$e] = (($local_hooks[$e] // []) + ($tpl_hooks[$e] // []) | unique))) end
    | if $allow == [] then . else .permissions.allow = $allow end
    | if $tpl_skills == null then . else .skillOverrides = ((.skillOverrides // {}) * $tpl_skills) end
  ' "${target}" "${template}" >"${tmp}"
else
  jq -S . "${template}" >"${tmp}"
fi

mv "${tmp}" "${target}"
trap - EXIT
echo "Merged Claude defaults into ${target}"
