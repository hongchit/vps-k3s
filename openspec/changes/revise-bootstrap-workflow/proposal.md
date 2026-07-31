## Why

Review of the Phase 1/2 guidance surfaced five gaps before a real bootstrap is
attempted: the provider and host guidance omits IPv6 entirely; the documented
sequence opens a temporary public SSH rule on the Linode Cloud Firewall even
though Linode's Lish console can perform the same initial hardening without
ever exposing SSH publicly; Cloudflare edge configuration is documented
*before* the host is hardened, which is backwards once Lish removes the need
for early public SSH; the numbered "3.2 Checkpoints" section reads out of
order because it depends on Tailscale content in section "3.3" that appears
after it; and several command blocks across `docs/` are not consistently
paired with a verification command and its expected result, which this
project's own style rules already require. This change corrects all five
before any operator runs the guidance against a real Linode.

## What Changes

- **Add IPv6 coverage** to the provider/edge and host layers: Cloudflare
  `AAAA` records alongside `A` records, Linode Cloud Firewall and host `ufw`
  rules for IPv6 (or an explicit, justified decision to disable IPv6 at the
  Linode/network level instead), and `/etc/hosts` IPv6 mapping (already
  partially present in `hardening.md`, now made a first-class, verified step).
- **BREAKING (sequence)**: Remove the temporary source-IP-restricted public
  SSH firewall rule from the bootstrap sequence entirely. Initial hardening
  (patching, hostname, timezone, operator account, key installation, service
  audit) is performed over the **Linode Lish console**, which requires no
  inbound firewall rule. The Linode Cloud Firewall is created default-deny
  for SSH from the start — only TCP 443 is opened, and only once Cloudflare
  is configured.
- **BREAKING (sequence)**: Reorder the four setup phases so **Cloudflare
  DNS/Origin CA configuration happens after host hardening and Tailscale are
  verified**, not before. The provider/edge document now splits into (a) an
  early "create the Linode + attach a default-deny firewall" step that
  precedes hardening, and (b) a later "configure Cloudflare DNS, Full
  (strict), Origin CA" step that follows Tailscale verification, so no
  temporary public SSH access is ever granted to reach Cloudflare
  configuration.
- **Reorder Tailscale before access restriction** within the host document:
  Tailscale installation, tagging, ACL grant, and verification (currently
  section 3.3, referenced out of order by checkpoints in 3.2) becomes its own
  step performed immediately after the operator account and key are verified
  over Lish, and strictly before any SSH/firewall restriction step. This
  removes the forward-reference and matches the actual dependency: SSH
  connectivity must be provable over Tailscale before it is safe to restrict
  the Lish/console-only path.
- **Rename all `docs/*.md` files with a two-digit sequence prefix** matching
  the operator's run order (e.g. `01-architecture.md`, `02-linode-foundation.md`,
  `03-hardening.md`, `04-cloudflare-edge.md`, `05-k3s-setup.md`, ...), and
  update every cross-reference: `README.md`'s project guide list,
  `scripts/validate.sh`'s required-file list, `AGENTS.md` if it links docs,
  and every in-repo relative Markdown link between these documents.
- **Require every operator-run command to include its verification command
  and expected result** as an explicit, non-optional part of each numbered
  step (not deferred to a later "Verification" subsection only) across the
  documents touched by this change; audit `hardening.md` and the
  provider/edge document line by line against this rule as part of this
  change, since they are being rewritten for the sequence changes above.

Non-goals: this change does not alter the K3s installation, administration,
maintenance, or workload-handoff guidance beyond updating their cross-links
to the renamed files. It does not add IPv6 support to K3s pod/service
networking (K3s defaults are IPv4-only in this design; IPv6 here is limited
to provider firewall, DNS, and host reachability).

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `linode-edge-foundation`: provider firewall is default-deny for SSH from
  instance creation (no temporary public SSH rule); Cloudflare DNS/Origin CA
  configuration is sequenced after host hardening and Tailscale verification
  instead of before it; IPv6 is explicitly addressed in DNS records and
  firewall rules.
- `ubuntu-host-baseline`: initial hardening is performed over the Lish console
  instead of a temporary public SSH session; Tailscale installation and
  verification is sequenced immediately after operator-account setup and
  strictly before any SSH/firewall restriction step; IPv6 is explicitly
  addressed in `/etc/hosts` and host firewall rules; every command a step
  asks the operator to run is paired with a verification command and its
  expected result.

## Impact

- `docs/*.md`: all nine files renamed with numeric prefixes; `linode-cloudflare.md`
  and `hardening.md` substantially restructured (phase split/reorder,
  Lish-based bootstrap, IPv6 additions, inline verification); the remaining
  files get cross-reference updates only.
- `README.md`: project guide list updated to the new filenames and order.
- `scripts/validate.sh`: required-file list updated to the new filenames.
- `AGENTS.md`: checked and updated if it references specific doc filenames.
- No code, cluster, or remote-infrastructure impact — this is a documentation
  and sequencing change authored and validated entirely inside the Dev
  Container, per this project's execution boundary.
