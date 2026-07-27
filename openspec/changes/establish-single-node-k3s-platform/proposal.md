## Why

The project needs reviewed, reproducible guidance for turning a new 4 GB Linode
into a deliberately simple, single-node K3s portfolio platform. The current
documentation is only a starting outline, contains conflicting Ubuntu targets,
and does not yet cover the agreed Cloudflare, Tailscale, upgrade, or private
administration model.

## What Changes

- Standardize the target on Ubuntu Server 26.04 LTS and document a
  human-operated Linode bootstrap with provider and host firewall safeguards.
- Establish Tailscale as the private administration path for SSH, the
  Kubernetes API, and permanent Headlamp access, without granting the VPS an
  access path back to operator devices.
- Install one K3s server with embedded SQLite, default K3s networking, Traefik,
  Kubernetes Secret encryption at rest, scoped namespaces/RBAC, and bounded
  workload resources.
- Put public application ingress behind proxied Cloudflare DNS, restrict origin
  HTTPS to Cloudflare, and use a Cloudflare Origin CA certificate with Full
  (strict) mode instead of Let's Encrypt.
- Configure Ubuntu unattended security updates and K3s stable-channel automated
  upgrades in documented maintenance windows with verification and failure
  handling.
- Provide k9s and a continuously running, Tailscale-only Headlamp service for
  administration.
- Define a handoff boundary under which the Python portfolio project supplies
  all application, PostgreSQL/pgvector, Kestra, Prometheus, and Grafana workload
  details; all such containers are nevertheless managed by K3s.
- Document recreation and verification rather than high availability or formal
  disaster recovery.
- Keep all VPS, provider, DNS, firewall, SSH, and remote installation actions as
  explicit human operations. Local validation scripts will not connect to or
  modify remote systems.

Non-goals include multi-node or HA Kubernetes, an external K3s datastore,
custom CNI networking, GitOps, external secret management, off-site backup
automation, database operators, Rancher, CrowdSec, AIDE, Wazuh/OSSEC, Loki,
service mesh, or deployment of the Python portfolio workloads themselves.

## Capabilities

### New Capabilities

- `linode-edge-foundation`: Human-operated Linode and Cloudflare prerequisites,
  firewall boundaries, origin TLS, account safeguards, and recovery-console
  checkpoints.
- `ubuntu-host-baseline`: Reproducible Ubuntu 26.04 LTS bootstrap, SSH and
  Tailscale access, AppArmor, updates, logging, and host firewall guidance.
- `single-node-k3s`: Installation and verification of a single K3s server using
  embedded SQLite, default networking, Traefik, encrypted Secrets, and bounded
  multi-project workload foundations.
- `private-cluster-administration`: Least-privilege administration through
  Tailscale, k9s, kubectl, and a permanent private Headlamp service.
- `automated-platform-maintenance`: Controlled Ubuntu security updates and K3s
  stable-channel automated upgrades, including maintenance windows, status
  checks, and failure handling.
- `portfolio-workload-handoff`: Contract separating the reusable platform from
  Python, PostgreSQL/pgvector, Kestra, Prometheus, and Grafana deployment
  details.

### Modified Capabilities

None. No main OpenSpec capabilities exist yet.

## Impact

The change will revise the repository's README and operational documentation
and may add local-only validation helpers and example configuration. It affects
the documented human operation of a Linode account, one Linode VPS, a
Cloudflare zone, a Tailscale tailnet, Ubuntu, and K3s. It will not perform those
remote changes.

Secrets—including provider tokens, SSH private keys, Tailscale credentials,
Cloudflare Origin CA private keys, kubeconfigs, K3s tokens, and real
infrastructure identifiers—remain outside Git. Examples use explicit
placeholders and least-privilege credentials.

Operational guidance will be reconciled with current primary sources,
including the [Ubuntu 26.04 LTS release
notes](https://documentation.ubuntu.com/release-notes/26.04/), [Linode Cloud
Firewall documentation](https://techdocs.akamai.com/cloud-computing/docs/getting-started-with-cloud-firewalls),
[K3s installation and upgrade documentation](https://docs.k3s.io/), [Cloudflare
Origin CA documentation](https://developers.cloudflare.com/ssl/origin-configuration/origin-ca/),
and [Tailscale documentation](https://tailscale.com/docs/).
