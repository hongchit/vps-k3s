#!/usr/bin/env bash
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

mapfile -d '' shell_files < <(
  find .devcontainer scripts -type f -name '*.sh' -print0
)

for shell_file in "${shell_files[@]}"; do
  bash -n "${shell_file}"
done

shellcheck "${shell_files[@]}"
shfmt -d -i 2 -ci .devcontainer/post-create.sh scripts

markdownlint-cli2 \
  "README.md" \
  "AGENTS.md" \
  "docs/**/*.md"

yq . .devcontainer/docker-compose.yml >/dev/null
yq . openspec/config.yaml >/dev/null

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

printf '%s\n' 'validation passed'
