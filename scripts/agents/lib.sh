# shellcheck shell=bash
# Shared helpers, sourced by the installers in this directory.

FAILURES=()

# Run a command; on failure record it for finish() and keep its exit code.
run() {
  echo "+ $*"
  "$@"
  local rc=$?
  if [[ $rc -ne 0 ]]; then
    echo "  ! exit $rc: $*" >&2
    FAILURES+=("$* (exit $rc)")
  fi
  return "$rc"
}

# Exit before any change is made, listing every missing command at once.
require() {
  local cmd missing=()
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
  done
  if [[ ${#missing[@]} -gt 0 ]]; then
    echo "error: missing required command(s): ${missing[*]}" >&2
    exit 1
  fi
}

# Print the failure summary and exit 1, or print the success message.
finish() {
  if [[ ${#FAILURES[@]} -gt 0 ]]; then
    echo ""
    echo "WARNING: ${#FAILURES[@]} command(s) failed:"
    printf '  - %s\n' "${FAILURES[@]}"
    exit 1
  fi
  echo "$1"
}
