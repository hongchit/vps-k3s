# Project Instructions

## Execution boundary

- Run project commands and make project changes inside the Dev Container.
- Treat all VPS, SSH, cloud-provider, firewall, and k3s installation actions as
  deliberate human operations.
- Do not make remote connections or provision infrastructure from automated
  lifecycle or validation scripts.

## OpenSpec workflow

- Use `openspec-explore` while requirements or operational tradeoffs are unclear.
- Use `openspec-propose` before adding or changing deployment guidance or scripts.
- Review proposal, specifications, design, and tasks before applying a change.
- Keep provider provisioning, host hardening, and k3s configuration separated.

## Security and documentation

- Never commit credentials, tokens, private keys, kubeconfigs, or real
  infrastructure identifiers.
- Use explicit placeholders in examples and document where real values belong.
- Prefer current primary sources and record the date operational guidance was
  reviewed.
- Explain prerequisites, effects, verification, failure handling, and recovery
  for commands that a human operator may run.
