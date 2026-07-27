# VPS k3s Guidance

This repository is a documentation-first workspace for reviewed, reproducible,
human-operated deployment of a single-node K3s platform. The target is one
initially 4 GB Linode running Ubuntu Server 26.04 LTS, fronted by proxied
Cloudflare DNS, administered privately over Tailscale, and handed off to an
independently owned Python portfolio project for workload deployment. See
[Architecture and responsibilities](docs/architecture.md) for the full layer
breakdown and non-goals.

## Safety boundary

The Dev Container authors and validates documentation and local helper
scripts. It does not provision a Linode, change a Linode or Cloudflare
firewall/DNS setting, connect over SSH or Tailscale, or install or upgrade K3s
on a remote host. A human operator reviews and executes all remote actions;
see [Architecture and responsibilities](docs/architecture.md#execution-boundary).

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

# Start Antigravity and complete its browser or remote authorization flow.
agy

openspec config list
openspec list
openspec validate --all --strict --no-interactive
```

For automatic setup, update checks, manual upgrades, and recovery guidance,
see the [Dev Container lifecycle scripts](.devcontainer/README.md).

## Project guide

- [Roadmap](docs/roadmap.md)
- [Architecture and responsibilities](docs/architecture.md)
- [Linode and Cloudflare foundation](docs/linode-cloudflare.md)
- [Ubuntu and Tailscale baseline](docs/hardening.md)
- [Single-node k3s setup](docs/k3s-setup.md)
- [Private cluster administration](docs/administration.md)
- [Automated maintenance](docs/maintenance.md)
- [Portfolio workload handoff](docs/workload-handoff.md)
- [Secrets and private information](docs/secrets.md)
- [Primary references](docs/references.md)

## OpenSpec

OpenSpec uses its core skill workflow in this repository:

1. Use `openspec-explore` to investigate an unclear operational decision.
2. Use `openspec-propose` for a concrete documentation or script change.
3. Review the generated proposal, specifications, design, and tasks.
4. Use `openspec-apply-change` after approval.
5. Validate and archive completed changes.

The `establish-single-node-k3s-platform` change turned the roadmap phases into
reviewed, testable guidance. Future proposals should extend or revise
individual layers rather than re-scope the whole platform.

## License

This project is available under the [MIT License](LICENSE).
