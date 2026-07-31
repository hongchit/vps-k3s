## MODIFIED Requirements

### Requirement: Provider foundation is established before exposure
The guidance SHALL require a human operator to create the Ubuntu 26.04 LTS
Linode, verify provider-console (Lish/Glish) recovery, and attach a
default-deny Linode Cloud Firewall — with **no inbound SSH rule of any
kind, temporary or otherwise** — before enabling public workload ingress.
Initial hardening SHALL be performed over the Lish console rather than a
temporary public SSH allowance; the firewall SHALL open TCP 443 only after
Cloudflare configuration ([Public ingress is Cloudflare-only](#requirement-public-ingress-is-cloudflare-only))
is complete.

#### Scenario: New VPS bootstrap
- **WHEN** an operator prepares a new Linode
- **THEN** the documented sequence attaches a default-deny firewall with no
  SSH rule, verifies Lish console access, and performs initial hardening over
  Lish before any inbound firewall rule beyond the eventual TCP 443 rule is
  ever added

#### Scenario: Operator attempts a temporary public SSH rule
- **WHEN** an operator considers adding a source-IP-restricted TCP 22 rule to
  reach the host before Tailscale is available
- **THEN** the documented guidance identifies the Lish console as the correct
  path instead and does not instruct adding any public SSH firewall rule

### Requirement: Public ingress is Cloudflare-only
The guidance SHALL expose portfolio HTTP traffic through proxied Cloudflare
DNS using both `A` and `AAAA` records where the Linode has a routable IPv6
address, and SHALL restrict origin HTTPS traffic to current published
Cloudflare IPv4 and IPv6 source ranges at both provider and host boundaries.
Cloudflare DNS and Origin CA configuration SHALL be performed only after host
hardening and Tailscale access are verified, per the `ubuntu-host-baseline`
capability's "Administrative access is proven before restriction"
requirement.

#### Scenario: Direct origin request
- **WHEN** a public client connects directly to the origin address rather
  than through Cloudflare, over IPv4 or IPv6
- **THEN** the provider or host firewall rejects the HTTPS connection on
  both address families

#### Scenario: IPv6-only client
- **WHEN** a public client without IPv4 connectivity resolves the portfolio
  hostname
- **THEN** Cloudflare returns a proxied `AAAA` record and the request
  succeeds through the same Cloudflare-only path as an IPv4 client

#### Scenario: Cloudflare configuration is attempted before hardening
- **WHEN** an operator has only just created the Linode and default-deny
  firewall
- **THEN** the documented sequence directs the operator to complete host
  hardening and Tailscale verification first, before configuring Cloudflare
  DNS or the Origin CA certificate

## ADDED Requirements

### Requirement: IPv6 is an explicit, verified part of the edge boundary
The guidance SHALL document whether the Linode has a routable IPv6 address
and, if so, SHALL cover it explicitly in the Linode Cloud Firewall rule set
(inbound TCP 443 from Cloudflare's published IPv6 ranges) and in the
recurring Cloudflare source-range review. If the operator's Linode or plan
lacks IPv6, the guidance SHALL record that as an explicit decision rather
than silently omitting it.

#### Scenario: IPv6 present
- **WHEN** the created Linode has a routable IPv6 address
- **THEN** the firewall rule set and Cloudflare IP-range review both include
  the current Cloudflare IPv6 ranges from <https://www.cloudflare.com/ips/>,
  and verification commands are shown for both address families with their
  expected results

#### Scenario: IPv6 absent or intentionally unused
- **WHEN** the Linode has no routable IPv6 address, or the operator chooses
  not to enable it
- **THEN** the guidance records this as a deliberate, dated decision rather
  than leaving IPv6 unaddressed
