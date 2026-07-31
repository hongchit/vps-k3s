# Linode Foundation

Reviewed: 2026-07-30

This phase establishes the provider layer before any host hardening,
Cloudflare configuration, or K3s installation: one Ubuntu 26.04 LTS Linode
behind a default-deny Linode Cloud Firewall that opens **no inbound SSH rule
at all** — initial hardening in [Hardening, part 1: Lish bootstrap and
Tailscale](301-hardening-bootstrap.md) is performed entirely over the Linode
Lish console. Cloudflare DNS and Origin CA configuration is a later, separate
step — see [Cloudflare edge](302-cloudflare-edge.md) — performed only after
the host is hardened and reachable over Tailscale. See [Architecture and
responsibilities](101-architecture.md) for how this layer relates to the
host, cluster, and workload layers, and [Primary references](801-references.md)
for the cited sources.

All steps below are performed by a human operator through the Linode Cloud
Manager, the Linode CLI, or the Lish console. No repository script performs
any of these actions.

## 1. Linode prerequisites

Before creating the instance, the operator confirms:

- **Account MFA** is enabled on the Linode account.
- **Credential scope**: if the Linode CLI or API is used, the personal access
  token is scoped to the minimum required permissions (Linodes,
  Firewalls, and optionally Domains) and stored outside Git in a password
  manager or OS keychain — never in `.env` or `.env.example`.
- **Usage and transfer alerts** are enabled in Cloud Manager (Longview or
  account-level usage notifications) so unexpected compute or transfer
  growth is visible before it becomes a billing surprise.
- **Image**: select the current Ubuntu Server 26.04 LTS image offered by
  Linode at creation time. If Linode has not yet published a 26.04 image,
  stop and either wait for it or select the closest supported Ubuntu LTS and
  record the deviation in this file until 26.04 is available.
- **Plan**: start with the 4 GB shared-CPU Linode (2 vCPU / 4 GB RAM / 80 GB
  disk at review time). This meets K3s's minimum requirements with headroom
  for the portfolio workloads described in [Portfolio workload
  handoff](701-workload-handoff.md).
- **Region**: choose the region closest to the operator and expected
  audience; record the choice outside Git if it is considered sensitive.
- **IPv6**: confirm at creation time whether the plan/region assigns a
  routable IPv6 address (`/128` SLAAC address plus an optional routed
  `/64`). Current Linode plans assign one by default; if this Linode has
  none, record that explicitly here as a deliberate deviation rather than
  leaving IPv6 unaddressed in [2. Default-deny Linode Cloud
  Firewall](#2-default-deny-linode-cloud-firewall) and [Hardening, part
  1](301-hardening-bootstrap.md).
- **Console (Lish/Glish) recovery**: confirm the operator can reach the
  Linode's Lish or Glish console from Cloud Manager before any firewall
  change. This is the **only** access path used for initial hardening in
  [Hardening, part 1](301-hardening-bootstrap.md) — there is no temporary
  public SSH rule to fall back on.

  ```bash
  # From the Linode CLI, confirm the instance and its assigned addresses
  linode-cli linodes view <LINODE_ID> --json | jq '.[0].ipv4, .[0].ipv6'
  ```

  Expect the IPv4 list to contain the instance's public address, and the
  `ipv6` field to show a `<IPV6_ADDRESS>/128` entry if the plan has IPv6.
  Open the Lish console from Cloud Manager (Linodes → the instance →
  Launch Console) and confirm a login prompt appears — this is the
  recovery path used throughout this project.
- **Resize considerations**: record that resizing to a larger plan is a
  brief-downtime, human-triggered operation in Cloud Manager, not something
  this repository automates. [Portfolio workload handoff](701-workload-handoff.md)
  documents the checkpoints that should trigger a resize.

## 2. Default-deny Linode Cloud Firewall

Attach a Linode Cloud Firewall to the instance **before** it serves any
traffic.

Inbound policy: **default deny**, with only this explicit accept rule:

| Rule | Protocol/Port | Source | Purpose |
| --- | --- | --- | --- |
| HTTPS | TCP 443 | Current Cloudflare IPv4 and IPv6 ranges (placeholder: `<CLOUDFLARE_IP_RANGES>`, from <https://www.cloudflare.com/ips/>) | Public application ingress |

No SSH rule is added at any point — not temporarily, not source-restricted.
Initial hardening runs over the Lish console
([1](#1-linode-prerequisites)); the steady-state SSH path is private, over
Tailscale, established in [Hardening, part 1](301-hardening-bootstrap.md).
The TCP 443 rule above is not added until [Cloudflare
edge](302-cloudflare-edge.md) is configured — until then, the firewall has
no accept rules at all, which is safe because nothing is listening publicly
yet.

Outbound policy: default accept is acceptable for a single portfolio host.

Do not add a rule for TCP 6443 (Kubernetes API) here, or ever on the public
interface — see [Hardening, part 1](301-hardening-bootstrap.md).

Verification:

```bash
# From Cloud Manager or the Linode CLI, after attaching the firewall
linode-cli firewalls list
linode-cli firewalls rules-list <FIREWALL_ID>
```

Confirm the firewall shows `inbound_policy: DROP` and, before [Cloudflare
edge](302-cloudflare-edge.md) is configured, **no** inbound rules at all:

```bash
linode-cli firewalls rules-list <FIREWALL_ID> --json | jq '.inbound | length'
# Expected: 0 (until the TCP 443 rule is added in 302-cloudflare-edge.md)
```

## Firewall source-range review and recovery

Cloudflare's published IP ranges change infrequently but do change. Review
them on a recurring schedule (for example, quarterly, or whenever Cloudflare
connectivity issues are suspected) once the TCP 443 rule exists — see
[Cloudflare edge: firewall source-range review](302-cloudflare-edge.md#firewall-source-range-review-and-recovery)
for the full procedure, including recovery paths.

**Recovery if an incorrect firewall rule blocks all traffic**: use the Lish
or Glish console (verified in [1](#1-linode-prerequisites)) to reach the
host directly, bypassing the provider firewall entirely for local diagnosis,
then correct the firewall rule from Cloud Manager.
