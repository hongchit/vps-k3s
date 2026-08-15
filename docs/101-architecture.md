# Architecture and Responsibilities

Reviewed: 2026-07-30

This platform turns one Ubuntu Server 26.04 LTS Linode, sized initially at
4 GB, into a deliberately simple single-node K3s host for disposable
portfolio demonstrations. It favors simple configuration, controlled
exposure, secret protection, and reproducible recreation over availability.
Downtime and loss of workload data are accepted.

## Layers and ownership

Guidance is organized into four layers so each can be reviewed, executed, and
repeated independently. No layer's proposal or script may perform another
layer's remote actions.

| Layer | Owns | Guidance |
| --- | --- | --- |
| Provider and edge | Linode account, Linode Cloud Firewall, Cloudflare DNS and Origin CA | [Linode foundation](201-linode-foundation.md), [Cloudflare edge](302-cloudflare-edge.md) |
| Host | Ubuntu bootstrap, operator account, Tailscale, host firewall, AppArmor, logging, unattended updates | [Hardening, part 1: Lish bootstrap and Tailscale](301-hardening-bootstrap.md), [Hardening, part 2: baseline services](303-hardening-baseline.md) |
| Cluster | K3s installation, Secret encryption, namespaces/RBAC/quotas, the Flux GitOps platform and project onboarding, K3s upgrades | [Single-node K3s setup](401-k3s-setup.md), [Flux GitOps platform](402-flux-gitops.md), [Automated maintenance](601-maintenance.md) |
| Administration | kubectl, k9s, private Headlamp | [Private cluster administration](501-administration.md) |
| Workload | Python application, PostgreSQL/pgvector, Kestra, Prometheus, Grafana | [Portfolio workload handoff](701-workload-handoff.md) (contract only; deployment lives in the Python project) |

Every `docs/*.md` file is prefixed with the hundreds-group of the layer it
belongs to and a run-order sequence within that group (`1xx` overview, `2xx`
provider foundation, `3xx` host, `4xx` cluster, `5xx` administration, `6xx`
maintenance, `7xx` workload, `8xx` references) — reading the files in
ascending numeric order is the operator's run order. The host layer's `3xx`
files are split around the provider/edge layer's `302` file because
Cloudflare edge configuration is deliberately sequenced *after* the first
half of host hardening (Lish bootstrap through Tailscale verification and
SSH restriction) and *before* the second half (AppArmor, logging, updates) —
see [Hardening, part 1](301-hardening-bootstrap.md) for why. `roadmap.md`
and `secrets.md` are cross-cutting and stay unprefixed.

This project stops at the workload handoff. It never deploys the Python
application, its database, or its observability stack.

## Trust and traffic boundary

```text
Public client -> Cloudflare -> provider firewall -> host firewall -> Traefik

Operator device -> Tailscale -> SSH / Kubernetes API / private Headlamp

VPS -X-> operator devices
```

- Public HTTP/HTTPS traffic reaches the host only through proxied Cloudflare
  DNS, and origin HTTPS is restricted to current Cloudflare source ranges at
  both the provider and host firewalls.
- Administrative access (SSH, the Kubernetes API, Headlamp) is reachable only
  over Tailscale from authorized operator devices.
- The tailnet grant is directional: the VPS never receives a general path
  back to operator devices.

## Non-goals

This platform intentionally excludes:

- Multi-node or high-availability Kubernetes, and an external K3s datastore.
- Custom CNI networking, advanced network policy, or a service mesh.
- Flux image automation/promotion, SOPS, or Argo CD — this platform's
  GitOps scope is source (`GitRepository`) and reconciliation
  (`Kustomization`) only; see [Flux GitOps platform](402-flux-gitops.md).
- External secret management, database operators, or Rancher.
- CrowdSec, AIDE, Wazuh/OSSEC, or Loki.
- Off-site backup automation or formal disaster-recovery objectives.
- Deployment of the Python portfolio application, PostgreSQL/pgvector,
  Kestra, Prometheus, or Grafana — see
  [Portfolio workload handoff](701-workload-handoff.md).

## Execution boundary

All Linode, Cloudflare, Tailscale, SSH, and K3s installation or configuration
actions described in this repository's guidance are deliberate, human-run
operations performed outside the Dev Container. Local repository scripts
(`scripts/check-environment.sh`, `scripts/validate.sh`) and any future
lifecycle helpers make no remote connection to a VPS, cloud provider, DNS
provider, firewall, Tailscale control plane, or Kubernetes API, and do not
mutate remote infrastructure. See [AGENTS.md](../AGENTS.md) for the
enforceable version of this boundary and [Secrets and private
information](secrets.md) for what must never be committed.
