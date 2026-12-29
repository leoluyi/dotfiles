#!/usr/bin/env bash
# Check the vendored Claude statusline against upstream and 3-way merge new upstream changes.
# Clean merge: writes the result and bumps the marker; review `git diff` and commit.
# Conflict: leaves files untouched and prints how to finish with an agent.

set -uo pipefail

repo="kamranahmedse/claude-statusline"
dotfiles="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
local_file="${dotfiles}/common_dotfiles/.claude/statusline.sh"
marker="${dotfiles}/common_dotfiles/.claude/statusline.upstream"

base="$(cat "$marker" 2>/dev/null)"
head="$(git ls-remote "https://github.com/${repo}.git" HEAD 2>/dev/null | cut -f1)"
if [[ -z "$base" || -z "$head" ]]; then
  echo "WARN: statusline upstream check skipped (no marker or no network)" >&2
  exit 0
fi
if [[ "$base" == "$head" ]]; then
  echo "statusline: up to date with ${repo}@${head:0:7}"
  exit 0
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
# git protocol, not raw.githubusercontent.com: works wherever ls-remote does
git init -q "$tmp/repo"
fetch() { git -C "$tmp/repo" show "$1:bin/statusline.sh" >"$2"; }
if ! git -C "$tmp/repo" fetch -q --depth=1 "https://github.com/${repo}.git" "$base" "$head" 2>/dev/null \
    || ! fetch "$base" "$tmp/base" || ! fetch "$head" "$tmp/theirs"; then
  echo "WARN: statusline upstream fetch failed" >&2
  exit 0
fi

compare="https://github.com/${repo}/compare/${base:0:7}...${head:0:7}"
if cmp -s "$tmp/base" "$tmp/theirs"; then
  echo "$head" >"$marker"
  echo "statusline: upstream moved to ${head:0:7}, bin/statusline.sh unchanged; marker bumped"
  exit 0
fi

cp "$local_file" "$tmp/ours"
if git merge-file -p -L local -L "upstream@${base:0:7}" -L "upstream@${head:0:7}" \
    "$tmp/ours" "$tmp/base" "$tmp/theirs" >"$tmp/merged"; then
  cat "$tmp/merged" >"$local_file"  # keep inode: ~/.claude/statusline.sh is a symlink to it
  echo "$head" >"$marker"
  echo "statusline: auto-merged upstream ${base:0:7} -> ${head:0:7} ($compare)"
  echo "  review: git -C \"$dotfiles\" diff -- common_dotfiles/.claude/statusline.sh, then commit"
else
  echo "NOTICE: statusline upstream ${base:0:7} -> ${head:0:7} conflicts with local patches; nothing changed."
  echo "  changes: $compare"
  echo "  ask an agent: \"Rebase common_dotfiles/.claude/statusline.sh onto ${repo}@${head:0:7}," \
    "keep local patches (compact threshold, yolo detection), then write ${head} to common_dotfiles/.claude/statusline.upstream\""
fi
