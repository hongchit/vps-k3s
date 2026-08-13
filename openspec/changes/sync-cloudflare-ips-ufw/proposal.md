## Why

The Cloudflare source-IP restriction on inbound HTTPS currently lives only
on the Linode Cloud Firewall, per `302-cloudflare-edge.md`'s documented
manual review procedure — but that provider-side restriction has never
actually been applied to the real infrastructure, and automating it from
the host would require a Linode API token with firewall-write scope living
on the VPS, a secret class this project has deliberately never needed
(`secrets.md`). Meanwhile the host firewall (`ufw`) allows `443/tcp` from
anywhere with no source restriction at all
([301-hardening-bootstrap.md](../../../docs/301-hardening-bootstrap.md#4-host-firewall)),
even though
[101-architecture.md](../../../docs/101-architecture.md#trust-and-traffic-boundary)
already claims the restriction applies "at both the provider and host
firewalls" — the host side of that claim is not actually implemented.
Separately, the operator needs a documented, git-tracked way to reach the
origin directly from one or more known addresses (bypassing Cloudflare
entirely, e.g. for direct testing), which does not exist today.

This change makes the host `ufw` firewall a real, automated,
self-updating, git-documented Cloudflare-only enforcement point, additive
to whatever the provider firewall is currently doing — the Linode Cloud
Firewall is not touched, referenced, or assumed to be in any particular
state by this change — and adds a configurable allowlist of static
"designated" IPs/CIDRs the operator maintains outside Git.

## What Changes

- Add a host-level, self-updating enforcement of "inbound public web
  traffic accepted only from Cloudflare's current published ranges, or
  from a small, operator-maintained allowlist of designated static
  IPs/CIDRs, on whichever ports are configured" — implemented entirely in
  the host `ufw` firewall. The Linode Cloud Firewall is not modified by
  this change.
- Add a documented, git-tracked script (`scripts/update-cloudflare-ufw.sh`
  in this repo, installed on the host at
  `/usr/local/sbin/update-cloudflare-ufw.sh`) that fetches Cloudflare's
  current published IPv4/IPv6 ranges, validates the response, reads a
  host-local configuration file for the exposed port set and any
  designated static IPs, and idempotently replaces a clearly-tagged block
  of `ufw` allow rules — without touching the unrelated `tailscale0`-scoped
  SSH/Kubernetes-API rules.
- Base the Cloudflare-range rule-management approach on
  [drvy/ufw-cloudflare](https://github.com/drvy/ufw-cloudflare) (MIT
  licensed): per-range `ufw allow from <ip> to any port <ports> proto tcp
  comment <tag>` rules, and add/purge functions keyed off that comment
  tag. This project adapts rather than vendors that script — see
  `design.md` for what's added on top.
- Add a configurable designated-IP allowlist sourced from a host-local
  configuration file at `/etc/default/update-cloudflare-ufw` — the
  conventional Ubuntu location for a service's shell-sourced
  configuration, matching e.g. `/etc/default/ufw` — containing `PORTS=`
  (space-separated ports, default `443`) and `DESIGNATED_IPS=`
  (space-separated static IPs/CIDRs, default empty). This file lives only
  on the host and is never committed: real IP addresses are explicitly
  listed in `secrets.md` as material to keep outside Git. This repository
  tracks only a placeholder template,
  `scripts/update-cloudflare-ufw.default.example`, following the same
  `.example` convention already used by `.env.example`.
- Make the exposed port set configurable via that same file instead of
  hardcoded to `443`. Today only HTTPS (`443/tcp`) is publicly exposed; the
  script manages whatever port set the operator configures (default `443`,
  with `80` addable later) without a code change.
- Document a no-git deployment path: the operator copies the script and
  the config template to the host (via `scp`/`rsync` over the
  already-established Tailscale SSH path, or by pasting contents through a
  heredoc in an interactive Tailscale SSH or Lish session) — the host
  never needs `git` installed or a clone of this repository.
- Add a `systemd` service + timer that runs this script unattended on a
  recurring schedule (daily), logs its outcome, and fails loudly (non-zero
  exit, journal entry) without changing the live Cloudflare-sourced rules
  if the fetch or validation fails. The designated-IP rules, sourced
  locally with no network dependency, are re-applied on every run
  regardless of the Cloudflare fetch outcome.
- Update `docs/301-hardening-bootstrap.md` (host firewall section) to add
  the script-driven rule set, the configuration file, and the human-run
  deployment steps, layered on top of the existing baseline `ufw allow
  443/tcp` rule. No other document in this repository's provider/edge
  layer (`201-linode-foundation.md`, `302-cloudflare-edge.md`) is touched
  by this change — the Linode Cloud Firewall's current rules, whatever
  they are, remain entirely out of scope.

## Capabilities

### New Capabilities

- `cloudflare-ip-ufw-sync`: host-level, self-updating enforcement of
  "inbound public web traffic accepted only from Cloudflare's current
  published ranges or a small, operator-maintained designated-IP
  allowlist, on whichever ports the operator has configured," including
  the fetch/validate/apply script, its configurable port and designated-IP
  configuration (via `/etc/default/update-cloudflare-ufw`), its no-git
  deployment path, its unattended schedule, safe failure behavior, and
  operator verification/recovery steps. This is additive to, and
  independent of, whatever restriction (if any) exists on the Linode Cloud
  Firewall.

### Modified Capabilities

(none — no existing `openspec/specs/` capability governs firewall behavior
yet, so this change introduces the first one rather than modifying one)

## Impact

- **Documentation**: `docs/301-hardening-bootstrap.md` (host firewall
  section 4, adds the script/service/timer/config-file content and
  verification). No other document is modified by this change.
- **Host system**: a new tracked file `scripts/update-cloudflare-ufw.sh`
  (linted by `scripts/validate.sh` like every other script in this repo),
  plus a tracked template `scripts/update-cloudflare-ufw.default.example`,
  deployed to `/usr/local/sbin/update-cloudflare-ufw.sh` and
  `/etc/default/update-cloudflare-ufw` respectively on the host, a new
  `systemd` service unit and timer unit (documented, not tracked as
  files — consistent with this repo's other unattended `systemd` units),
  and additional `ufw` allow rules — all applied by the human operator per
  updated docs, using only the existing Tailscale SSH path or Lish/Glish,
  and never requiring `git` on the host. No repository script performs any
  remote action.
- **Provider firewall**: untouched by this change. Whatever state the
  Linode Cloud Firewall's `443/tcp` rule is in today is unaffected; this
  change neither assumes nor requires it to be Cloudflare-restricted.
- **Out of scope**: Cloudflare DNS/Origin CA configuration, Traefik/K3s
  ingress configuration, DigitalOcean provisioning, any WAF/IDS/IPS
  tooling, and any change to the Linode Cloud Firewall or
  `302-cloudflare-edge.md`'s existing manual review procedure.
