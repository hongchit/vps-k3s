#!/usr/bin/env bash
set -euo pipefail

# Automatic post-create setup called by devcontainer.json after the container is
# created. It prepares writable private-state mounts, installs pinned support
# tools and latest agent CLIs, and selects OpenSpec skill delivery.

readonly OPENSPEC_VERSION="1.6.0"
readonly MARKDOWNLINT_VERSION="0.23.1"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
# shellcheck source=.devcontainer/agent-tools.sh
source "${SCRIPT_DIR}/agent-tools.sh"

sudo install -d -o vscode -g vscode \
  /home/vscode/.cache \
  /home/vscode/.codex \
  /home/vscode/.claude \
  /home/vscode/.gemini
sudo chown vscode:vscode \
  /home/vscode/.cache \
  /home/vscode/.codex \
  /home/vscode/.claude \
  /home/vscode/.gemini

npm install --global --no-audit --no-fund \
  "@fission-ai/openspec@${OPENSPEC_VERSION}" \
  "markdownlint-cli2@${MARKDOWNLINT_VERSION}"

install_latest_npm_agent_tools
install_latest_antigravity

openspec config set delivery skills

openspec --version
markdownlint-cli2 --version
print_agent_tool_versions
