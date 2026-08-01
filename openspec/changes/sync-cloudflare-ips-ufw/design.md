## Context

Today the only place inbound `443/tcp` is restricted to Cloudflare's ranges
is the Linode Cloud Firewall, and the only documented way to keep that
current is a human diffing <https://www.cloudflare.com/ips/> against
`linode-cli firewalls rules-list` on a recurring-but-informal ("quarterly,
or whenever issues are suspected") cadence
([302-cloudflare-edge.md](../../../docs/302-cloudflare-edge.md#firewall-source-range-review-and-recovery)).
The host `ufw` rule for `443/tcp` currently has no source restriction at all
([301-hardening-bootstrap.md](../../../docs/301-hardening-bootstrap.md#4-host-firewall)),
which already contradicts
[101-architecture.md](../../../docs/101-architecture.md#trust-and-traffic-boundary)'s
claim that the restriction is enforced "at both the provider and host
firewalls."

This project deliberately keeps privileged credentials off the VPS: Linode
API tokens are explicitly listed as something to keep outside Git and, by
extension, off the host ([secrets.md](../../../docs/secrets.md)), and every
`linode-cli` invocation in the docs is run from the operator's own machine
against Cloud Manager, never from the VPS itself. Any design that keeps the
Linode Cloud Firewall as the automated enforcement point would need a
Linode API token with firewall-write scope living on the host (or a
webhook/CI credential with equivalent reach) — a new, more sensitive secret
class this project has not needed before.

## Goals / Non-Goals

**Goals:**

- Make the host `ufw` firewall the actual enforcement point for "inbound
  public web traffic only from Cloudflare, on whichever ports are
  currently exposed," matching what `101-architecture.md` already claims
  for `443/tcp` and extending it to cover `80/tcp` when the operator opts
  in.
- Keep the Cloudflare range list current without a stored cloud-provider
  credential, using only Cloudflare's unauthenticated published IP list
  endpoints.
- Make the refresh mechanism observable and git-documented (a script and
  systemd units the operator installs from this repo's docs), rather than a
  provider-console action with no local record.
- Fail safe: a bad or unreachable fetch must never leave the host with an
  exposed port fully open or fully closed — it keeps the last-known-good
  rule set and reports failure.
- Keep the change scoped to the public web-traffic path (`443/tcp`, and
  `80/tcp` when the operator enables it); SSH (22) and the Kubernetes API
  (6443) remain `tailscale0`-only, entirely bypassing Cloudflare, and are
  untouched by this script under any configuration or failure mode.
- Let the operator change which ports are Cloudflare-restricted (enable or
  disable `80/tcp` alongside `443/tcp`) by editing one value, not the
  script's logic.
- Let the operator install and update the script on the host without `git`
  or a repository clone present there.

**Non-Goals:**

- Automating the Linode Cloud Firewall itself (would require a stored
  provider credential on the host — rejected per Context above). The
  provider firewall's `443/tcp` rule becomes source-unrestricted and is
  otherwise unmanaged by automation.
- General intrusion detection, WAF, or rate limiting — Cloudflare's proxy
  and Traefik's hostname routing are the only application-layer controls in
  scope, unchanged by this proposal.
- DigitalOcean-specific tooling (future phase, per `roadmap.md`).
- Building an ipset-based or nftables-based implementation. Cloudflare
  publishes roughly 15 IPv4 and 7 IPv6 ranges — small enough that plain
  `ufw`/`iptables` rules are not a performance concern, so this design does
  not introduce `ipset` as a new dependency just to manage a list this
  size.

## Decisions

**Adapt [drvy/ufw-cloudflare](https://github.com/drvy/ufw-cloudflare)'s
rule-management pattern (MIT licensed) rather than inventing one or
vendoring it unmodified.**
That project's core mechanic — one `ufw allow from <range> to any port
<ports> proto tcp comment <tag>` rule per Cloudflare range, plus
add/purge functions keyed off the comment tag — is exactly the "idempotent,
scoped rule replacement" this design already needed, so this change reuses
it instead of designing rule tagging from scratch. It is adapted, not
vendored unmodified, because the upstream script: hardcodes ports `80,443`
with no way to run `443`-only (this project's current steady state);
has no validation of the fetched IP list before applying it (this design's
fail-safe requirement needs that); and doesn't fit this repo's
`shellcheck`/`shfmt` conventions or its prohibition on scripts invoking
remote-execution commands. `scripts/update-cloudflare-ufw.sh` credits the
upstream project in a header comment.

**Exposed ports are configurable, not hardcoded to `443`.**
Alternative considered: hardcode `443` since that's the only port exposed
today. Rejected because the operator has a concrete near-term need to also
expose `80/tcp` at times (e.g. an HTTP→HTTPS redirect at Traefik, or an
ACME HTTP-01 challenge), and re-editing a firewall script's internals every
time the exposed port set changes is exactly the kind of manual drift this
change is trying to eliminate. The script reads its port set from a small
list the operator edits in one place (a variable near the top of the
script, or an equivalent flag/config file) — adding or removing `80`
becomes a one-line change plus a re-run, not a rewrite. Default remains
`443` only, matching today's actual exposure.

**No-git deployment: copy the single script file over the existing
Tailscale SSH path, not a `curl` from a raw GitHub URL.**
Alternative considered: have the host `curl` the script directly from this
repository's raw GitHub URL at install time (or on every timer run).
Rejected for three reasons: it requires this repository to be — and
remain — publicly fetchable at a stable URL, which this project does not
guarantee ([secrets.md](../../../docs/secrets.md) says the repo *may* be
published, not that it is); it adds GitHub as a new trusted fetch source
for something that gets installed with root privileges, with no integrity
pinning beyond TLS; and if the repo were ever private, fetching it would
need a stored GitHub credential on the host — the same class of
host-stored-credential problem already rejected for the Linode API token
in Context above. Instead, the operator (who already has this repo cloned
locally, and already has a working Tailscale SSH session per
[301-hardening-bootstrap.md](../../../docs/301-hardening-bootstrap.md))
copies just this one file with `scp`/`rsync` over that existing path. A
heredoc-paste fallback (typing the script's contents directly into an
interactive Tailscale SSH or Lish session) is documented for cases where
`scp` isn't convenient or only the Lish console is available — this needs
no new tool and no git on the host either way.

**Enforcement point moves to the host; the provider firewall's exposed-port
rule(s) become source-unrestricted.**
Alternative considered: keep both layers restricted to Cloudflare ranges for
defense-in-depth. Rejected as the default because the only way to automate
the provider side requires a Linode API token on the host (see Context), and
a stale, manually-maintained provider allowlist that silently drifts from
the host's automated one is worse than a single, automated source of truth
— it creates false confidence that the provider layer is current when it
may not be. The provider firewall still default-denies every other port, so
SSH and the Kubernetes API are never exposed regardless of this change. An
operator who wants provider-level defense-in-depth can still do the manual
`linode-cli` review as an optional, explicitly-manual practice, but it is no
longer part of the documented steady-state design.

**Refresh mechanism: a script this repo owns and reviews, installed as a
`systemd` service/timer, not an installed third-party package (e.g. an
`apt`/`snap` package, or running the upstream `drvy/ufw-cloudflare` script
unmodified via its own install method) and not a `cron` job.**
`scripts/update-cloudflare-ufw.sh` is tracked and reviewable in the same PR
process as everything else in this repo, matches the project's existing
"Markdown documentation and Bash helper... scripts" artifact style, and —
unlike installing a third-party package or running an upstream script
as-is — lets this project add the validation, fail-safe, and
port-configurability behavior described elsewhere in this section without
forking and maintaining a separate upstream dependency. `systemd` (timer +
service) is used instead of `cron` because the host already relies on
`systemd` units for `unattended-upgrades` (`apt-daily-upgrade.timer`,
[601-maintenance.md](../../../docs/601-maintenance.md#61-ubuntu-unattended-security-updates))
and Tailscale, so this keeps one consistent mechanism for "things that run
unattended on this host" with built-in logging via `journalctl` — no new
log-handling story is needed.

**Idempotent replace of a tagged rule block, not a full `ufw reset`.**
The script deletes only the `ufw` rules it previously added (identified by
a fixed comment tag, e.g. `cloudflare-ufw-sync`, independent of which ports
are currently configured) and re-adds the current set, rather than
resetting all `ufw` rules and re-applying the entire ruleset from scratch.
This avoids any window where SSH/Kubernetes-API rules or `ufw`'s default
policies are absent, and avoids a dependency on the script also knowing
about rules it doesn't own — including when the configured port set itself
changes (e.g. adding `80/tcp`), since the tag, not the port, is what scopes
the script's ownership.

**Validation before apply; keep last-known-good on failure.**
The script fetches both `https://www.cloudflare.com/ips-v4` and
`.../ips-v6`, checks the response is non-empty and every line matches a
CIDR shape, and only then swaps the rule block. If either fetch fails or
validation fails, the script exits non-zero without touching `ufw`, so the
existing rules (from the last successful run, or from the operator's
initial manual setup) remain in force. This is the same "fail without
narrowing or widening access" posture already used for the Linode Cloud
Firewall recovery procedure.

**Daily schedule, matching `apt-daily-upgrade.timer`'s cadence.**
Cloudflare's ranges change infrequently, but a daily check is cheap
(two plain-text HTTP fetches) and bounds the worst-case staleness far
tighter than the current quarterly-or-ad-hoc manual review, without adding
an operationally distinct schedule for the operator to reason about
alongside the existing daily unattended-upgrades timer.

## Risks / Trade-offs

- **[Risk] Cloudflare's IP-range endpoints become unreachable or rate-limit
  the host** → Mitigation: fail-safe design keeps last-known-good rules;
  the operator still has Tailscale SSH and Lish/Glish console access
  regardless of `443` state, so this can never cause an access lockout, only
  degraded public HTTPS reachability, which is directly observable
  (`curl` from outside the tailnet) and diagnosable via
  `journalctl -u update-cloudflare-ufw`.
- **[Risk] Losing provider-level defense-in-depth** (previously, a host
  compromise or `ufw` misconfiguration would still be caught by the
  provider firewall) → Mitigation: documented as an accepted trade-off in
  Decisions above; an operator with a higher assurance bar can layer the
  manual provider-side review back in without contradicting this design, since
  nothing here prevents also restricting the provider firewall — it's just
  no longer required or automated by default.
- **[Risk] Script or timer silently stops running** (e.g. a `systemd` unit
  disabled after an OS upgrade) → Mitigation: verification steps in
  `301-hardening-bootstrap.md` include checking `systemctl status
  update-cloudflare-ufw.timer` and the rule block's age; this is a manual
  periodic check, same posture as the existing unattended-upgrades
  verification in `601-maintenance.md`.
- **[Trade-off] Migration for already-deployed hosts**: an operator who
  completed the old Phase 1/2 steps must re-run the updated provider and
  host firewall steps by hand; this is a one-time, documented, low-risk
  change (widening the provider rule, then installing the new host script)
  with no window where `443` is fully closed if done in that order.

## Migration Plan

1. On the host, install and enable the new script/service/timer, and
   confirm one successful run adds the tagged Cloudflare rule block to
   `ufw` (verified via `ufw status verbose`) **before** touching the
   provider firewall — this ensures the host-level restriction is live
   first.
2. Widen the Linode Cloud Firewall's rule(s) for the currently-exposed
   port(s) to `0.0.0.0/0`/`::/0`.
3. Re-run the edge-boundary verification in `302-cloudflare-edge.md`
   (direct-origin requests fail, Cloudflare-proxied requests succeed) to
   confirm the host is now the effective boundary.
4. Remove/redirect the old "Firewall source-range review and recovery"
   manual procedure in `302-cloudflare-edge.md` to point at the new
   host-side script and its `systemd` timer.

**Rollback**: if the host script misbehaves, disable its timer
(`systemctl disable --now update-cloudflare-ufw.timer`) and manually
restore a known Cloudflare-ranges `ufw` rule set (documented in
`301-hardening-bootstrap.md`), or temporarily re-narrow the Linode Cloud
Firewall's `443/tcp` rule back to Cloudflare ranges as a stop-gap while the
host issue is diagnosed — both actions use only Tailscale SSH or the
Lish/Glish console, neither of which this change touches.

## Open Questions

- Should the script also emit a metric/notification (beyond `journalctl`)
  on repeated failure, given this project has no monitoring stack
  (Prometheus/Grafana are explicitly out of scope per
  `101-architecture.md`)? Default answer for this change: no — rely on the
  same "operator checks logs/status periodically" posture already used for
  unattended-upgrades, and revisit only if a monitoring stack is ever added.
- Exact daily run time: align with or offset from `apt-daily-upgrade.timer`'s
  randomized window? Default answer: use `systemd`'s own randomized-delay
  support (`RandomizedDelaySec=`) rather than a fixed clock time, consistent
  with how the existing daily APT timer avoids a thundering-herd fixed time.
