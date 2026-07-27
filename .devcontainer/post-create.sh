#!/usr/bin/env bash
set -euo pipefail

readonly CODEX_VERSION="0.145.0"
readonly OPENSPEC_VERSION="1.6.0"
readonly CLAUDE_CODE_VERSION="2.1.220"
readonly MARKDOWNLINT_VERSION="0.23.1"

sudo install -d -o vscode -g vscode \
  /home/vscode/.cache \
  /home/vscode/.codex \
  /home/vscode/.claude
sudo chown vscode:vscode \
  /home/vscode/.cache \
  /home/vscode/.codex \
  /home/vscode/.claude

npm install --global --no-audit --no-fund \
  "@openai/codex@${CODEX_VERSION}" \
  "@fission-ai/openspec@${OPENSPEC_VERSION}" \
  "@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}" \
  "markdownlint-cli2@${MARKDOWNLINT_VERSION}"

openspec config set delivery skills

codex --version
openspec --version
claude --version
markdownlint-cli2 --version
