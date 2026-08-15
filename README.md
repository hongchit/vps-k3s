# VPS k3s Guidance

This repository is a documentation-first workspace for reviewed, reproducible,
human-operated deployment of a single-node K3s platform. The target is one
initially 4 GB Linode running Ubuntu Server 26.04 LTS, fronted by proxied
Cloudflare DNS, administered privately over Tailscale, and handed off to an
independently owned Python portfolio project for workload deployment. See
[Architecture and responsibilities](docs/101-architecture.md) for the full layer
breakdown and non-goals.

## Safety boundary

The Dev Container authors and validates documentation and local helper
scripts. It does not provision a Linode, change a Linode or Cloudflare
firewall/DNS setting, connect over SSH or Tailscale, or install or upgrade K3s
on a remote host. A human operator reviews and executes all remote actions;
see [Architecture and responsibilities](docs/101-architecture.md#execution-boundary).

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
- [Architecture and responsibilities](docs/101-architecture.md)
- [Linode foundation](docs/201-linode-foundation.md)
- [Hardening, part 1: Lish bootstrap and Tailscale](docs/301-hardening-bootstrap.md)
- [Cloudflare edge](docs/302-cloudflare-edge.md)
- [Hardening, part 2: baseline services](docs/303-hardening-baseline.md)
- [Single-node k3s setup](docs/401-k3s-setup.md)
- [Flux GitOps platform](docs/402-flux-gitops.md)
- [Private cluster administration](docs/501-administration.md)
- [Automated maintenance](docs/601-maintenance.md)
- [Portfolio workload handoff](docs/701-workload-handoff.md)
- [Secrets and private information](docs/secrets.md)
- [Primary references](docs/801-references.md)
- [Operator command cheatsheet](docs/802-cheatsheet.md)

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
