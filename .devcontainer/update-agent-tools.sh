#!/usr/bin/env bash
set -euo pipefail

# Manual operator entry point. Run this inside the Dev Container to update only
# Codex, Claude Code, and Antigravity, then print their installed versions;
# pinned OpenSpec and markdownlint-cli2 are intentionally left unchanged.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
# shellcheck source=.devcontainer/agent-tools.sh
source "${SCRIPT_DIR}/agent-tools.sh"

update_npm_agent_tools
install_latest_antigravity

printf '%s\n' 'Agent CLI versions after update:'
print_agent_tool_versions

printf '%s\n' \
  'OpenSpec and markdownlint-cli2 were not changed.' \
  'Restart Codex, Claude Code, and Antigravity if an updated client is already running.'
