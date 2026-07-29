#!/usr/bin/env bash

# Shared library sourced by the Dev Container lifecycle entry points; it is not
# called directly. It installs, checks, updates, and reports the selected agent
# CLIs while keeping their package list and Antigravity installer logic in one
# place. See .devcontainer/README.md for lifecycle use cases.

readonly NPM_AGENT_PACKAGES=(
  "@openai/codex"
  "@anthropic-ai/claude-code"
)
readonly ANTIGRAVITY_INSTALL_URL="https://antigravity.google/cli/install.sh"
readonly ANTIGRAVITY_BIN_DIR="/home/vscode/.local/bin"
readonly ANTIGRAVITY_BIN="${ANTIGRAVITY_BIN_DIR}/agy"
readonly NPM_BIN="${NPM_BIN:-npm}"
readonly CURL_BIN="${CURL_BIN:-curl}"

install_latest_npm_agent_tools() {
  local package_specs=()
  local package_name

  for package_name in "${NPM_AGENT_PACKAGES[@]}"; do
    package_specs+=("${package_name}@latest")
  done

  "${NPM_BIN}" install --global --no-audit --no-fund "${package_specs[@]}"
}

check_npm_agent_tool_updates() {
  "${NPM_BIN}" outdated --global "${NPM_AGENT_PACKAGES[@]}"
}

update_npm_agent_tools() {
  "${NPM_BIN}" update --global --no-audit --no-fund \
    "${NPM_AGENT_PACKAGES[@]}"
}

install_latest_antigravity() {
  local installer_root
  local installer_status=0

  installer_root="$(mktemp -d)"
  mkdir -p "${installer_root}/home" "${installer_root}/bin"
  "${CURL_BIN}" --fail --silent --show-error --location \
    "${ANTIGRAVITY_INSTALL_URL}" |
    HOME="${installer_root}/home" bash -s -- --dir "${installer_root}/bin" ||
    installer_status=$?
  if ((installer_status == 0)); then
    mkdir -p "${ANTIGRAVITY_BIN_DIR}"
    install -m 0755 "${installer_root}/bin/agy" "${ANTIGRAVITY_BIN}"
  fi
  rm -rf -- "${installer_root}"
  return "${installer_status}"
}

print_agent_tool_versions() {
  codex --version
  claude --version
  agy --version
}
