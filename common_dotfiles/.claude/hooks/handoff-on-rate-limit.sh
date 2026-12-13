#!/usr/bin/env bash
# PostToolUse: once the 5h rate limit crosses the threshold, tell Claude to stop and write a handoff.
# The handoff skill has disable-model-invocation, so Claude reads its SKILL.md instead of calling Skill.
# Hooks get no rate-limit data, so statusline.sh writes it to $state ("<pct> <reset_epoch>").
set -u
threshold="${CLAUDE_HANDOFF_RATE_PCT:-95}"
state="/tmp/claude/rate-limit-5h"

input=$(cat)
[ -f "$state" ] || exit 0
# Subagents can't hand off the main thread's work.
[ -n "$(jq -r '.agent_id // empty' <<<"$input")" ] && exit 0

read -r pct reset_epoch <"$state" || exit 0
[ "${pct:-0}" -ge "$threshold" ] 2>/dev/null || exit 0

session=$(jq -r '.session_id // "unknown"' <<<"$input")
marker="/tmp/claude/handoff-fired-${session}-${reset_epoch:-0}"
# Fire once per session per 5h window, or the handoff's own tool calls would loop.
[ -e "$marker" ] && exit 0
touch "$marker"

jq -n --arg pct "$pct" '{
  decision: "block",
  reason: ("5h rate limit at \($pct)%. Stop the current task now: do not start new work or finish the current step. Read ~/.claude/skills/handoff/SKILL.md and follow it right away to write the handoff document (the next session continues this task), then stop and tell the user where it was saved.")
}'
