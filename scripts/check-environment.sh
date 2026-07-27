#!/usr/bin/env bash
set -euo pipefail

readonly REQUIRED_COMMANDS=(
  bash
  curl
  git
  jq
  yq
  ssh
  shellcheck
  shfmt
  node
  npm
  codex
  openspec
  claude
  agy
  markdownlint-cli2
)

missing=0

for command_name in "${REQUIRED_COMMANDS[@]}"; do
  if command -v "${command_name}" >/dev/null 2>&1; then
    printf 'ok: %s\n' "${command_name}"
  else
    printf 'missing: %s\n' "${command_name}" >&2
    missing=1
  fi
done

if ((missing != 0)); then
  exit 1
fi

printf '\n'
node --version
npm --version
codex --version
openspec --version
claude --version
agy --version
shellcheck --version | head -n 2
shfmt --version
