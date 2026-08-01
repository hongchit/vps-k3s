## Why

The Cloudflare source-IP restriction on inbound HTTPS currently lives only
on the Linode Cloud Firewall, and keeping it current is a fully manual,
undocumented-cadence chore: an operator must fetch
<https://www.cloudflare.com/ips/>, diff it against the firewall's rule list
via `linode-cli`, and edit the provider firewall by hand
([302-cloudflare-edge.md](../../../docs/302-cloudflare-edge.md#firewall-source-range-review-and-recovery)).
Meanwhile the host firewall (`ufw`) allows `443/tcp` from anywhere with no
source restriction at all
([301-hardening-bootstrap.md](../../../docs/301-hardening-bootstrap.md#4-host-firewall)),
even though
[101-architecture.md](../../../docs/101-architecture.md#trust-and-traffic-boundary)
already claims the restriction applies "at both the provider and host
firewalls" — the host side of that claim is not actually implemented. A
provider-console-only control is also opaque to this repository: there is no
record of what ranges are currently applied, and recovery depends on the
operator remembering to redo the diff. Moving enforcement and refresh onto
the host, driven by a reviewable script and a systemd timer, gives this
project an automated, self-healing, git-documented control instead of a
manual provider-console chore, and closes the architecture/implementation gap.

## What Changes

- Move Cloudflare source-IP enforcement for inbound public web traffic from
  the Linode Cloud Firewall to the host `ufw` firewall. The Linode Cloud
  Firewall's rule(s) for the exposed port(s) become source-unrestricted
  (`0.0.0.0/0`/`::/0`) — it stays default-deny for every other port, so SSH
  and the Kubernetes API are still never exposed publicly at the provider
  tier.
- Add a documented, git-tracked script (`scripts/update-cloudflare-ufw.sh`
  in this repo, installed on the host at
  `/usr/local/sbin/update-cloudflare-ufw.sh`) that fetches Cloudflare's
  current published IPv4/IPv6 ranges, validates the response, and
  idempotently replaces a clearly-tagged block of `ufw` allow rules —
  without touching the unrelated `tailscale0`-scoped SSH/Kubernetes-API
  rules, which remain the operator's Cloudflare-bypassing administrative
  path exactly as before.
- Base the script's rule-management approach on
  [drvy/ufw-cloudflare](https://github.com/drvy/ufw-cloudflare) (MIT
  licensed): per-range `ufw allow from <ip> to any port <ports> proto tcp
  comment <tag>` rules, and add/purge functions keyed off that comment tag.
  This project adapts rather than vendors that script — see design.md for
  what's added on top (input validation, fail-safe-on-fetch-failure,
  configurable ports, this project's shellcheck/shfmt conventions).
- Make the exposed port set configurable instead of hardcoded to `443`.
  Today only HTTPS (`443/tcp`) is publicly exposed; the script manages
  whatever port set the operator configures (default `443`, with `80`
  addable later, e.g. for an HTTP→HTTPS redirect or an ACME HTTP-01
  challenge) without a code change.
- Document a no-git deployment path: the operator copies just this one
  script file to the host (via `scp`/`rsync` over the already-established
  Tailscale SSH path, or by pasting its contents through a heredoc in an
  interactive Tailscale SSH or Lish session) — the host never needs `git`
  installed or a clone of this repository.
- Add a `systemd` service + timer that runs this script unattended on a
  recurring schedule (daily), logs its outcome, and fails loudly (non-zero
  exit, journal entry) without changing the live rule set if the fetch or
  validation fails — the last-known-good rules stay in place rather than
  the host opening or closing `443` on a bad refresh.
- Update [201-linode-foundation.md](../../../docs/201-linode-foundation.md),
  [301-hardening-bootstrap.md](../../../docs/301-hardening-bootstrap.md),
  [302-cloudflare-edge.md](../../../docs/302-cloudflare-edge.md), and
  [101-architecture.md](../../../docs/101-architecture.md) to reflect the
  new enforcement point, the new host verification steps, and the new
  recovery procedure (host-side rollback instead of provider-console
  rollback).
- **BREAKING** (operational, not code): operators who already completed
  Phase 3 on an existing host must re-run the updated Linode Cloud Firewall
  and `ufw` steps to migrate enforcement; the old provider-only rule set is
  no longer sufficient on its own once the host firewall is expected to be
  the actual boundary.

## Capabilities

### New Capabilities

- `cloudflare-ip-ufw-sync`: host-level, self-updating enforcement of
  "inbound public web traffic accepted only from Cloudflare's current
  published ranges, on whichever ports the operator has configured,"
  including the fetch/validate/apply script, its configurable port set, its
  no-git deployment path, its unattended schedule, safe failure behavior,
  and operator verification/recovery steps.

### Modified Capabilities

(none — no existing `openspec/specs/` capability governs firewall behavior
yet, so this change introduces the first one rather than modifying one)

## Impact

- **Documentation**: `docs/201-linode-foundation.md` (firewall rule table
  and the "Firewall source-range review and recovery" cross-reference),
  `docs/301-hardening-bootstrap.md` (host firewall section 4, adds the
  script/service/timer content and verification), `docs/302-cloudflare-edge.md`
  (drops/redirects the manual provider-side review procedure), and
  `docs/101-architecture.md` (trust-and-traffic-boundary description).
  `docs/roadmap.md` phase summaries for Phase 1/2 get a one-line update if
  the enforcement point they describe changes.
- **Host system**: a new tracked file `scripts/update-cloudflare-ufw.sh`
  (linted by `scripts/validate.sh` like every other script in this repo),
  deployed to `/usr/local/sbin/update-cloudflare-ufw.sh` on the host, plus a
  new `systemd` service unit and timer unit, and a modified `ufw` rule set
  on the VPS — all applied by the human operator per updated docs, using
  only the existing Tailscale SSH path or Lish/Glish, and never requiring
  `git` on the host. No repository script performs any remote action
  (consistent with this project's existing `scripts/validate.sh` guardrail
  against remote execution from the Dev Container).
- **Provider firewall**: the Linode Cloud Firewall's `443/tcp` rule source
  list changes from Cloudflare ranges to unrestricted; every other rule
  (default-deny, no public SSH/6443) is unchanged.
- **Out of scope**: Cloudflare DNS/Origin CA configuration, Traefik/K3s
  ingress configuration, DigitalOcean provisioning, and any WAF/IDS/IPS
  tooling are unaffected by this change.
