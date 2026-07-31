# Cloudflare Edge

Reviewed: 2026-07-30

This phase configures public ingress through Cloudflare, **after** the host
is hardened and reachable only over Tailscale (completed in [Hardening,
part 1](301-hardening-bootstrap.md)). Configuring Cloudflare only at this
point means the Linode Cloud Firewall never needs a temporary public SSH
rule to protect: the only inbound rule this phase adds is TCP 443, restricted
to Cloudflare's published ranges, and administrative access already runs
over Tailscale. See [Architecture and responsibilities](101-architecture.md)
for how this layer relates to the host, cluster, and workload layers, and
[Primary references](801-references.md) for the cited sources.

All steps below are performed by a human operator through the Cloudflare
dashboard, its CLI/API, or the Linode Cloud Manager. No repository script
performs any of these actions.

## 1. Cloudflare DNS and Origin CA

1. Add the portfolio hostname(s) as **proxied** (orange-cloud) `A` **and**
   `AAAA` records pointing at the Linode's public IPv4 and IPv6 addresses
   (from [Linode foundation, step
   1](201-linode-foundation.md#1-linode-prerequisites)) — add the `AAAA`
   record only if the Linode has a routable IPv6 address. An unproxied
   (grey-cloud) record defeats the edge boundary and must not be used for
   public hostnames.

   Verify both records resolve through Cloudflare, not directly to the
   origin:

   ```bash
   dig +short A <PORTFOLIO_HOSTNAME>
   dig +short AAAA <PORTFOLIO_HOSTNAME>
   ```

   Expect Cloudflare's proxy IP ranges back (not `<LINODE_PUBLIC_IPV4>` or
   `<LINODE_PUBLIC_IPV6>` directly) — proxied records always resolve to
   Cloudflare's edge, never the origin.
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
   Secret on the host during [Single-node K3s setup](401-k3s-setup.md) (task
   4.4) and is not written to any tracked file.
6. Record the revocation procedure: if the private key is ever exposed,
   revoke the certificate immediately from the Cloudflare dashboard (SSL/TLS
   → Origin Server → the certificate → Revoke), issue a new one, and update
   the Kubernetes Secret.

## 2. Attach the TCP 443 firewall rule

Now that Cloudflare DNS is configured, add the TCP 443 rule to the Linode
Cloud Firewall created in [Linode foundation](201-linode-foundation.md#2-default-deny-linode-cloud-firewall)
(if not already present):

```bash
linode-cli firewalls rules-list <FIREWALL_ID>
```

Confirm the inbound rule set now contains exactly one rule: TCP 443 from
Cloudflare's current IPv4 and IPv6 ranges (`<CLOUDFLARE_IP_RANGES>`, from
<https://www.cloudflare.com/ips/>). There is still no SSH rule.

## 3. Verifying the edge boundary

After DNS, the provider firewall, and Traefik/Origin CA are all in place
(this final check depends on [Single-node K3s setup](401-k3s-setup.md) being
complete), verify from a network **not** on the tailnet:

```bash
# Should succeed: resolves to Cloudflare, TLS terminates at Cloudflare, then proxies to origin
curl -sSI https://<PORTFOLIO_HOSTNAME>/

# Should fail (connection refused/timeout): direct origin IP is not reachable on 443
# from a non-Cloudflare source, on either address family
curl -sSI --resolve "<PORTFOLIO_HOSTNAME>:443:<LINODE_PUBLIC_IPV4>" https://<PORTFOLIO_HOSTNAME>/ --max-time 5
curl -sSI --resolve "<PORTFOLIO_HOSTNAME>:443:<LINODE_PUBLIC_IPV6>" https://<PORTFOLIO_HOSTNAME>/ --max-time 5

# Should fail: SSH is not publicly reachable in the steady state, on either address family
nc -zv -w5 <LINODE_PUBLIC_IPV4> 22
nc -zv -w5 <LINODE_PUBLIC_IPV6> 22

# Should fail: the Kubernetes API is not publicly reachable
nc -zv -w5 <LINODE_PUBLIC_IPV4> 6443

# Should fail: no administrative UI (Headlamp) is publicly reachable
curl -sSI --max-time 5 https://<LINODE_PUBLIC_IPV4>:<HEADLAMP_PORT_IF_ANY>/
```

If the direct-origin request succeeds, the provider or host firewall is not
restricting TCP 443 to Cloudflare ranges — stop and re-check [Linode
foundation](201-linode-foundation.md#2-default-deny-linode-cloud-firewall)
and the host firewall in [Hardening, part
1](301-hardening-bootstrap.md#4-host-firewall) before continuing.

## Firewall source-range review and recovery

Cloudflare's published IP ranges change infrequently but do change. Review
them on a recurring schedule (for example, quarterly, or whenever Cloudflare
connectivity issues are suspected):

1. Fetch the current ranges from <https://www.cloudflare.com/ips/> (or
   `https://www.cloudflare.com/ips-v4` / `https://www.cloudflare.com/ips-v6`
   for the plain-text lists).
2. Diff them against the Linode Cloud Firewall's TCP 443 source list (both
   the IPv4 and IPv6 range lists).
3. Update the firewall rule to add new ranges and remove retired ones.
4. Re-run the [3. Verifying the edge boundary](#3-verifying-the-edge-boundary)
   checks to confirm Cloudflare traffic still succeeds and direct access
   still fails, on both address families.

**Recovery if a range update breaks public access**: the operator's
Tailscale-based SSH access (established in [Hardening, part
1](301-hardening-bootstrap.md)) and the Linode Lish/Glish console are
unaffected by this firewall rule, since neither depends on TCP 443. Use
either path to revert the firewall rule to its last-known-good source list,
or temporarily add `0.0.0.0/0` on TCP 443 only long enough to confirm the
application is otherwise healthy, then narrow it back to Cloudflare ranges
immediately.

**Recovery if an incorrect provider rule blocks all traffic**: use the Lish
or Glish console (verified in [Linode
foundation](201-linode-foundation.md#1-linode-prerequisites)) to reach the
host directly, bypassing the provider firewall entirely for local diagnosis,
then correct the firewall rule from Cloud Manager.

Continue to [Hardening, part 2](303-hardening-baseline.md) to finish the
host baseline (AppArmor, logging, unattended updates) — those steps do not
depend on or gate this phase.
