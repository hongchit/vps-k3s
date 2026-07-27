#!/usr/bin/env bash
set -euo pipefail

# Automatic post-start advisory called by devcontainer.json on every container
# start. It reports npm agent updates or registry failures but always exits
# successfully so an advisory cannot block startup.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
# shellcheck source=.devcontainer/agent-tools.sh
source "${SCRIPT_DIR}/agent-tools.sh"

set +e
outdated_output="$(check_npm_agent_tool_updates 2>&1)"
outdated_status=$?
set -e

case "${outdated_status}" in
  0) ;;
  1)
    printf '%s\n' \
      'Agent CLI updates are available:' \
      "${outdated_output}" \
      '' \
      'Update Codex, Claude Code, and Antigravity with:' \
      '  bash .devcontainer/update-agent-tools.sh'
    ;;
  *)
    printf '%s\n' \
      'warning: unable to check npm agent CLI updates; container startup will continue.' \
      "${outdated_output}" >&2
    ;;
esac

exit 0
