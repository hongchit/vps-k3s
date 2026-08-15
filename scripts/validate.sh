#!/usr/bin/env bash
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

readonly DOC_FILES=(
  README.md
  AGENTS.md
  .devcontainer/README.md
  docs/101-architecture.md
  docs/201-linode-foundation.md
  docs/301-hardening-bootstrap.md
  docs/302-cloudflare-edge.md
  docs/303-hardening-baseline.md
  docs/401-k3s-setup.md
  docs/402-flux-gitops.md
  docs/501-administration.md
  docs/601-maintenance.md
  docs/701-workload-handoff.md
  docs/801-references.md
  docs/802-cheatsheet.md
  docs/roadmap.md
  docs/secrets.md
)

mapfile -d '' shell_files < <(
  find .devcontainer scripts -type f -name '*.sh' -print0
)

for shell_file in "${shell_files[@]}"; do
  bash -n "${shell_file}"
done

shellcheck "${shell_files[@]}"
shfmt -d -i 2 -ci "${shell_files[@]}"

markdownlint-cli2 \
  "README.md" \
  "AGENTS.md" \
  ".devcontainer/**/*.md" \
  "docs/**/*.md"

yq . .devcontainer/docker-compose.yml >/dev/null
yq . openspec/config.yaml >/dev/null
jq --exit-status . .devcontainer/devcontainer.json >/dev/null

if [[ ! -L .agents/skills ]] ||
  [[ "$(readlink .agents/skills)" != '../.agent/skills' ]]; then
  printf '%s\n' \
    'error: .agents/skills must link to ../.agent/skills for Antigravity CLI.' >&2
  exit 1
fi

git check-ignore --quiet --no-index .env
git check-ignore --quiet --no-index private/example.txt
git check-ignore --quiet --no-index secrets/example.txt
git check-ignore --quiet --no-index kubeconfig.production
git check-ignore --quiet --no-index operator.pem

if git check-ignore --quiet --no-index .env.example; then
  printf '.env.example must remain trackable\n' >&2
  exit 1
fi

git diff --check

if command -v python3 >/dev/null 2>&1 || command -v pip3 >/dev/null 2>&1; then
  printf '%s\n' 'Python tooling is outside the selected project scope.' >&2
  exit 1
fi

if command -v docker >/dev/null 2>&1; then
  docker compose -f .devcontainer/docker-compose.yml config --quiet
else
  printf '%s\n' \
    'note: Docker CLI unavailable; Compose semantic validation is a host check.'
fi

# Reject conflicting Ubuntu release targets. This project targets 26.04 LTS
# exclusively; any other "Ubuntu NN.NN" reference is a stale or contradictory
# instruction that could send an operator down the wrong path.
conflicting_ubuntu_targets=0
while IFS= read -r match; do
  [[ -z "${match}" ]] && continue
  if [[ "${match}" != *' 26.04' ]]; then
    printf 'error: conflicting Ubuntu release referenced: %s\n' "${match}" >&2
    conflicting_ubuntu_targets=1
  fi
done < <(grep -RnoE 'Ubuntu( Server)? [0-9]{2}\.(04|10)' "${DOC_FILES[@]}" || true)
if ((conflicting_ubuntu_targets != 0)); then
  exit 1
fi

# Reject credential-shaped material (private key headers, cloud/API token
# shapes) in any tracked-candidate file. This is a pattern-based safety net,
# not a substitute for keeping real secrets out of the repository entirely.
readonly SECRET_PATTERN='-----BEGIN (RSA |OPENSSH |EC |DSA )?PRIVATE KEY-----|AKIA[0-9A-Z]{16}|tskey-[A-Za-z0-9_-]{20,}'
if git ls-files -z | xargs -0 grep -lnoE "${SECRET_PATTERN}" 2>/dev/null | grep -q .; then
  printf 'error: possible credential material found in a tracked file\n' >&2
  git ls-files -z | xargs -0 grep -noE "${SECRET_PATTERN}" 2>/dev/null >&2 || true
  exit 1
fi

# Reject prohibited remote operations in lifecycle/validation scripts. These
# scripts must only author and validate local files; they must never
# connect to a VPS, cloud provider, DNS provider, firewall, Tailscale
# control plane, or Kubernetes API.
readonly PROHIBITED_REMOTE_PATTERN='(^|[;&|[:space:]])(ssh|scp|sftp|rsync|tailscale|kubectl|helm|linode-cli)[[:space:]]+[^[:space:]]'
if grep -nE "${PROHIBITED_REMOTE_PATTERN}" "${shell_files[@]}"; then
  printf 'error: a lifecycle script contains a prohibited remote-operation command\n' >&2
  exit 1
fi

# Reject malformed shell examples inside fenced ```bash/```sh code blocks in
# documentation. Placeholders like <TOKEN> are meta-variables for a human
# operator to replace, not real shell syntax, and read as redirection
# operators when they end a line unquoted; substitute a safe stand-in before
# checking so this only catches actual syntax errors, not the placeholder
# convention itself.
check_markdown_shell_blocks() {
  local file="$1"
  local in_block=0
  local block=""
  local line
  while IFS= read -r line || [[ -n "${line}" ]]; do
    if ((in_block == 0)) && [[ "${line}" =~ ^\`\`\`(bash|sh)[[:space:]]*$ ]]; then
      in_block=1
      block=""
      continue
    fi
    if ((in_block == 1)) && [[ "${line}" == '```' ]]; then
      in_block=0
      local sanitized_block
      sanitized_block=$(printf '%s' "${block}" | sed -E 's/<[A-Za-z0-9_]+>/PLACEHOLDER/g')
      local error_output
      if ! error_output=$(bash -n <<<"${sanitized_block}" 2>&1); then
        printf 'error: malformed shell example in %s\n%s\n' "${file}" "${error_output}" >&2
        return 1
      fi
      continue
    fi
    if ((in_block == 1)); then
      block+="${line}"$'\n'
    fi
  done <"${file}"
}

for doc_file in "${DOC_FILES[@]}"; do
  [[ -f "${doc_file}" ]] || continue
  check_markdown_shell_blocks "${doc_file}"
done

# Reject invalid OpenSpec artifacts where they exist.
if command -v openspec >/dev/null 2>&1 && [[ -d openspec/changes ]]; then
  openspec validate --all --strict --no-interactive
fi

printf '%s\n' 'validation passed'
