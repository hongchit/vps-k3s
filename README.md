# VPS k3s Guidance

This repository is a documentation-first workspace for exploring and preparing
human-operated deployment of k3s on a VPS. The initial reference target is one
Linode running Ubuntu 24.04 LTS.

## Safety boundary

The Dev Container authors and validates documentation and local helper scripts.
It does not provision a Linode, connect over SSH, change a firewall, or install
k3s on a remote host. A human operator reviews and executes all remote actions.

Never commit credentials, private keys, kubeconfigs, tokens, or real
infrastructure identifiers. See [Secrets and private information](docs/secrets.md).

## Getting started

1. Open `vps-k3s.code-workspace` in VS Code.
2. Reopen the workspace in its Dev Container.
3. Run `scripts/check-environment.sh`.
4. Run `scripts/validate.sh`.
5. Restart Codex, Claude Code, and Antigravity after the initial OpenSpec setup
   so they discover the generated project skills.

Authentication is interactive and intentionally excluded from container setup:

```bash
codex login --device-auth
codex login status

claude auth login
claude auth status

openspec config list
openspec list
openspec validate --all --strict --no-interactive
```

## Project guide

- [Roadmap](docs/roadmap.md)
- [Ubuntu hardening](docs/hardening.md)
- [Single-node k3s setup](docs/k3s-setup.md)
- [Secrets and private information](docs/secrets.md)
- [Primary references](docs/references.md)

## OpenSpec

OpenSpec uses its core skill workflow in this repository:

1. Use `openspec-explore` to investigate an unclear operational decision.
2. Use `openspec-propose` for a concrete documentation or script change.
3. Review the generated proposal, specifications, design, and tasks.
4. Use `openspec-apply-change` after approval.
5. Validate and archive completed changes.

No initial deployment proposal is included. The first proposal should turn one
roadmap phase into reviewed, testable guidance.

## License

This project is available under the [MIT License](LICENSE).
