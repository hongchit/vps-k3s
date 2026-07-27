# Architecture and Responsibilities

Reviewed: 2026-07-27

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
| Provider and edge | Linode account, Linode Cloud Firewall, Cloudflare DNS and Origin CA | [Linode and Cloudflare foundation](linode-cloudflare.md) |
| Host | Ubuntu bootstrap, operator account, Tailscale, host firewall, AppArmor, logging, unattended updates | [Ubuntu and Tailscale baseline](hardening.md) |
| Cluster | K3s installation, Secret encryption, namespaces/RBAC/quotas, K3s upgrades | [Single-node K3s setup](k3s-setup.md), [Automated maintenance](maintenance.md) |
| Administration | kubectl, k9s, private Headlamp | [Private cluster administration](administration.md) |
| Workload | Python application, PostgreSQL/pgvector, Kestra, Prometheus, Grafana | [Portfolio workload handoff](workload-handoff.md) (contract only; deployment lives in the Python project) |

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
- Custom CNI networking, advanced network policy, GitOps, or a service mesh.
- External secret management, database operators, or Rancher.
- CrowdSec, AIDE, Wazuh/OSSEC, or Loki.
- Off-site backup automation or formal disaster-recovery objectives.
- Deployment of the Python portfolio application, PostgreSQL/pgvector,
  Kestra, Prometheus, or Grafana — see
  [Portfolio workload handoff](workload-handoff.md).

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
