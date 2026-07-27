# Linode and Cloudflare Foundation

Reviewed: 2026-07-27

This phase establishes the provider and edge layer before any host
hardening or K3s installation: one Ubuntu 26.04 LTS Linode behind a
default-deny Linode Cloud Firewall, with public HTTP/HTTPS reachable only
through proxied Cloudflare DNS. See [Architecture and
responsibilities](architecture.md) for how this layer relates to the host,
cluster, and workload layers, and [Primary references](references.md) for
the cited sources.

All steps below are performed by a human operator through the Linode Cloud
Manager, the Cloudflare dashboard, or their respective CLIs. No repository
script performs any of these actions.

## 2.1 Linode prerequisites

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
  handoff](workload-handoff.md).
- **Region**: choose the region closest to the operator and expected
  audience; record the choice outside Git if it is considered sensitive.
- **Console (Lish/Glish) recovery**: confirm the operator can reach the
  Linode's Lish or Glish console from Cloud Manager before any SSH or
  firewall change. This is the break-glass path used throughout [Ubuntu and
  Tailscale baseline](hardening.md).
- **Resize considerations**: record that resizing to a larger plan is a
  brief-downtime, human-triggered operation in Cloud Manager, not something
  this repository automates. [Portfolio workload handoff](workload-handoff.md)
  documents the checkpoints that should trigger a resize.

## 2.2 Default-deny Linode Cloud Firewall

Attach a Linode Cloud Firewall to the instance **before** it serves any
traffic.

Inbound policy: **default deny**, with only these explicit accept rules:

| Rule | Protocol/Port | Source | Purpose |
| --- | --- | --- | --- |
| Bootstrap SSH (temporary) | TCP 22 | Operator's current public IP/32 (placeholder: `<OPERATOR_BOOTSTRAP_IP>/32`) | Initial access only, per [Ubuntu and Tailscale baseline](hardening.md) |
| HTTPS | TCP 443 | Current Cloudflare IPv4 and IPv6 ranges (placeholder: `<CLOUDFLARE_IP_RANGES>`, from <https://www.cloudflare.com/ips/>) | Public application ingress |

Outbound policy: default accept is acceptable for a single portfolio host.

Do not add a rule for TCP 6443 (Kubernetes API) or SSH from `0.0.0.0/0` here.
The Kubernetes API and the steady-state SSH path are private, over Tailscale,
and are not exposed through the provider firewall at all — see [Ubuntu and
Tailscale baseline](hardening.md). The bootstrap SSH rule above is removed
once Tailscale access is verified (task 3.2/3.3).

Verification:

```bash
# From Cloud Manager or the Linode CLI, after attaching the firewall
linode-cli firewalls list
linode-cli firewalls rules-list <FIREWALL_ID>
```

Confirm the firewall shows `inbound_policy: DROP` and only the two rules
above.

## 2.3 Cloudflare DNS and Origin CA

1. Add the portfolio hostname(s) as **proxied** (orange-cloud) `A`/`AAAA`
   records pointing at the Linode's public IP. An unproxied (grey-cloud)
   record defeats the edge boundary and must not be used for public
   hostnames.
2. Set the zone's SSL/TLS encryption mode to **Full (strict)**. This mode
   requires the origin to present a certificate Cloudflare trusts and
   rejects plaintext or self-signed origins.
3. Create a **Cloudflare Origin CA certificate** (dashboard: SSL/TLS →
   Origin Server → Create Certificate, or `cloudflare-origin-ca` API) scoped
   to the portfolio hostname(s), with a validity period the operator can
   realistically track (Cloudflare's maximum is 15 years, but a shorter
   value such as 1 year makes expiry tracking meaningful).
4. Record the certificate's **expiry date** outside Git (for example, in the
   operator's password manager or calendar) with a reminder set well before
   expiry. **Cloudflare does not notify on Origin CA expiry.**
5. Download the certificate and private key once. The private key is never
   committed to this repository; it is injected directly into a Kubernetes
   Secret on the host during [Single-node K3s setup](k3s-setup.md) (task
   4.4) and is not written to any tracked file.
6. Record the revocation procedure: if the private key is ever exposed,
   revoke the certificate immediately from the Cloudflare dashboard (SSL/TLS
   → Origin Server → the certificate → Revoke), issue a new one, and update
   the Kubernetes Secret.

## 2.4 Verifying the edge boundary

After DNS, the provider firewall, and Traefik/Origin CA are all in place
(this final check depends on [Single-node K3s setup](k3s-setup.md) being
complete), verify from a network **not** on the tailnet and **not** the
bootstrap IP:

```bash
# Should succeed: resolves to Cloudflare, TLS terminates at Cloudflare, then proxies to origin
curl -sSI https://<PORTFOLIO_HOSTNAME>/

# Should fail (connection refused/timeout): direct origin IP is not reachable on 443
# from a non-Cloudflare source
curl -sSI --resolve "<PORTFOLIO_HOSTNAME>:443:<LINODE_PUBLIC_IP>" https://<PORTFOLIO_HOSTNAME>/ --max-time 5

# Should fail: SSH is not publicly reachable in the steady state
nc -zv -w5 <LINODE_PUBLIC_IP> 22

# Should fail: the Kubernetes API is not publicly reachable
nc -zv -w5 <LINODE_PUBLIC_IP> 6443

# Should fail: no administrative UI (Headlamp) is publicly reachable
curl -sSI --max-time 5 https://<LINODE_PUBLIC_IP>:<HEADLAMP_PORT_IF_ANY>/
```

If the direct-origin request succeeds, the provider or host firewall is not
restricting TCP 443 to Cloudflare ranges — stop and re-check [2.2](#22-default-deny-linode-cloud-firewall)
and the host firewall in [Ubuntu and Tailscale baseline](hardening.md) before
continuing.

## 2.5 Firewall source-range review and recovery

Cloudflare's published IP ranges change infrequently but do change. Review
them on a recurring schedule (for example, quarterly, or whenever Cloudflare
connectivity issues are suspected):

1. Fetch the current ranges from <https://www.cloudflare.com/ips/> (or
   `https://www.cloudflare.com/ips-v4` / `-v6` for the plain-text lists).
2. Diff them against the Linode Cloud Firewall's TCP 443 source list.
3. Update the firewall rule to add new ranges and remove retired ones.
4. Re-run the [2.4](#24-verifying-the-edge-boundary) verification to confirm
   Cloudflare traffic still succeeds and direct access still fails.

**Recovery if a range update breaks public access**: the operator's
Tailscale-based SSH access (established in [Ubuntu and Tailscale
baseline](hardening.md)) and the Linode Lish/Glish console are unaffected by
this firewall rule, since neither depends on TCP 443. Use either path to
revert the firewall rule to its last-known-good source list, or temporarily
add `0.0.0.0/0` on TCP 443 only long enough to confirm the application is
otherwise healthy, then narrow it back to Cloudflare ranges immediately.

**Recovery if an incorrect provider rule blocks all traffic**: use the Lish
or Glish console (verified in [2.1](#21-linode-prerequisites)) to reach the
host directly, bypassing the provider firewall entirely for local diagnosis,
then correct the firewall rule from Cloud Manager.
