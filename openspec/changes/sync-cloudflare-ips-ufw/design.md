## Context

Today the only place inbound `443/tcp` is restricted to Cloudflare's ranges
is the Linode Cloud Firewall, per `302-cloudflare-edge.md`'s documented,
manual, recurring review. In practice that provider-side restriction has
never actually been applied to the real infrastructure, and automating it
from the host would require a Linode API token with firewall-write scope
living on the VPS — a secret class this project has deliberately never
needed (Linode API tokens are explicitly listed as material to keep
outside Git and, by extension, off the host, per
[secrets.md](../../../docs/secrets.md); every `linode-cli` invocation in
the docs runs from the operator's own machine against Cloud Manager, never
from the VPS itself). The host `ufw` rule for `443/tcp` currently has no
source restriction at all
([301-hardening-bootstrap.md](../../../docs/301-hardening-bootstrap.md#4-host-firewall)),
which already contradicts
[101-architecture.md](../../../docs/101-architecture.md#trust-and-traffic-boundary)'s
claim that the restriction is enforced "at both the provider and host
firewalls."

That credential constraint rules out automating the provider firewall from
the host, but it does not require touching the provider firewall at all.
This change treats the provider layer as entirely out of scope: it neither
assumes a particular provider-firewall state nor changes one, and instead
makes the host `ufw` firewall a real, automated, self-updating
Cloudflare-only enforcement point on its own — closing the
`101-architecture.md` gap regardless of what the provider layer is doing.

Separately, the operator has a standing need to reach the origin directly
from one or more known addresses — bypassing Cloudflare's proxy entirely,
for example to test the origin directly — with no documented, git-tracked
way to do that today. Since Cloudflare's published ranges are the only
thing this design can safely fetch and trust automatically, any additional
address has to come from the operator's own static configuration, not
from a fetched source.

## Goals / Non-Goals

**Goals:**

- Make the host `ufw` firewall an automated, self-updating enforcement
  point for "inbound public web traffic only from Cloudflare's current
  ranges or the operator's own designated IPs, on whichever ports are
  currently exposed" — matching what `101-architecture.md` already claims
  for `443/tcp` and extending it to cover `80/tcp` when the operator opts
  in. This is additive to the host's existing posture; the provider
  firewall's configuration is unaffected either way.
- Let the operator maintain a small, static allowlist of designated
  IPs/CIDRs (for direct, Cloudflare-bypassing access) that persists across
  script runs, stored using the conventional Ubuntu service-configuration
  pattern (`/etc/default/<name>`) rather than an invented format.
- Keep the Cloudflare range list current without a stored cloud-provider
  credential, using only Cloudflare's unauthenticated published IP list
  endpoints.
- Make the refresh mechanism observable and git-documented (a script and
  systemd units the operator installs from this repo's docs), rather than
  a provider-console action with no local record.
- Fail safe on the Cloudflare-range portion: a bad or unreachable fetch
  must never leave the host with a configured port's Cloudflare-sourced
  access fully open or fully closed — it keeps the last-known-good
  Cloudflare rule set and reports failure. The designated-IP allowlist,
  being purely local configuration with no network dependency, is
  recomputed and re-applied on every run regardless of the Cloudflare
  fetch outcome.
- Keep the change scoped to the public web-traffic path (`443/tcp`, and
  `80/tcp` when the operator enables it); SSH (22) and the Kubernetes API
  (6443) remain `tailscale0`-only, entirely bypassing Cloudflare, and are
  untouched by this script under any configuration or failure mode.
- Let the operator change which ports are Cloudflare-restricted, and which
  IPs are designated, by editing one configuration file, not the script's
  logic.
- Let the operator install and update the script on the host without `git`
  or a repository clone present there.

**Non-Goals:**

- Modifying the Linode Cloud Firewall in any way. This change does not
  widen, narrow, or otherwise touch the provider firewall's rules, and
  does not assume any particular state for it — that layer, and
  `302-cloudflare-edge.md`'s existing documented procedure for it, are
  entirely out of scope and unedited by this change.
- Automating the Linode Cloud Firewall itself (would require a stored
  provider credential on the host — rejected per Context above,
  independent of the separate decision to also leave the provider layer
  unmodified).
- General intrusion detection, WAF, or rate limiting — Cloudflare's proxy
  and Traefik's hostname routing are the only application-layer controls
  in scope, unchanged by this proposal.
- DigitalOcean-specific tooling (future phase, per `roadmap.md`).
- Building an ipset-based or nftables-based implementation. Cloudflare
  publishes roughly 15 IPv4 and 7 IPv6 ranges, and the designated-IP list
  is expected to stay small — plain `ufw`/`iptables` rules are not a
  performance concern at this scale, so this design does not introduce
  `ipset` as a new dependency.
- A dynamic, auto-detecting designated-IP mechanism (e.g. resolving the
  operator's current public IP automatically). The designated-IP list is
  static, operator-edited configuration, matching a typical home/office
  connection — this keeps the script's only network dependency the
  Cloudflare fetch.

## Decisions

**Adapt [drvy/ufw-cloudflare](https://github.com/drvy/ufw-cloudflare)'s
rule-management pattern (MIT licensed) rather than inventing one or
vendoring it unmodified.**
That project's core mechanic — one `ufw allow from <range> to any port
<ports> proto tcp comment <tag>` rule per Cloudflare range, plus
add/purge functions keyed off the comment tag — is exactly the "idempotent,
scoped rule replacement" this design already needed, so this change reuses
it instead of designing rule tagging from scratch, and extends the same
tag family to cover designated-IP rules too. It is adapted, not vendored
unmodified, because the upstream script: hardcodes ports `80,443` with no
way to run `443`-only (this project's current steady state); has no
validation of the fetched IP list before applying it (this design's
fail-safe requirement needs that); has no concept of a static allowlist
alongside the fetched ranges; and doesn't fit this repo's
`shellcheck`/`shfmt` conventions or its prohibition on scripts invoking
remote-execution commands. `scripts/update-cloudflare-ufw.sh` credits the
upstream project in a header comment.

**Exposed ports and designated IPs are both configurable, sourced from one
file, not hardcoded or passed as flags on every invocation.**
Alternative considered: hardcode `443` and offer no designated-IP concept,
since that's the only port exposed today and no allowlist exists yet.
Rejected — the operator has a concrete near-term need for both: exposing
`80/tcp` at times (e.g. an HTTP→HTTPS redirect, or an ACME HTTP-01
challenge), and reaching the origin directly from a known address.
Alternative considered: pass `PORTS`/`DESIGNATED_IPS` as command-line flags
on every invocation instead of a file. Rejected — the `systemd` service
unit would need to hardcode or template those values anyway, and a
`/etc/default` file is exactly what `EnvironmentFile=` in a `systemd` unit
is designed to source, keeping the service unit itself generic and the
values editable in one place without touching the unit or the script.

**Store the port set and the designated-IP allowlist in
`/etc/default/update-cloudflare-ufw`, following the conventional Ubuntu
pattern for a service's local configuration (the same pattern as
`/etc/default/ufw`, `/etc/default/grub`), and never track the real file in
this repository.**
Alternative considered: track the real configuration file in this
repository so the operator's setup is fully reproducible from a clone.
Rejected — per [secrets.md](../../../docs/secrets.md), real IP addresses
are explicitly listed as material to keep outside Git, and a designated IP
is by definition the operator's own real address. This repository tracks
only a placeholder template, `scripts/update-cloudflare-ufw.default.example`
(using RFC 5737 documentation-range placeholder IPs, matching
`.env.example`'s existing convention), and the operator creates the real
`/etc/default/update-cloudflare-ufw` directly on the host by copying and
editing that template — never through a committed file.

**Designated-IP rules are recomputed and re-applied on every run
independent of whether the Cloudflare fetch succeeds, sharing the
Cloudflare rules' tag family so one `--purge` clears both.**
Alternative considered: treat the entire managed rule set (Cloudflare
ranges + designated IPs) as a single all-or-nothing unit, so a Cloudflare
fetch failure also leaves designated-IP rules untouched from the last run
instead of recomputed fresh. Rejected — the designated-IP list has no
network dependency and no failure mode analogous to an unreachable
Cloudflare endpoint; recomputing it fresh from local config on every run
(including runs where the Cloudflare portion falls back to last-known-good)
keeps the operator's own allowlist immediately responsive to a config-file
edit without waiting on Cloudflare's endpoints to be reachable. Both rule
families still share one comment-tag scheme so a single `--purge` recovers
the whole managed block at once, and both are validated with the same
CIDR-shape check before being applied (see "Validation before apply"
below) so a typo in `DESIGNATED_IPS` fails the same way a corrupted
Cloudflare fetch would, rather than silently opening unintended access.

**Host `ufw` enforcement is additive, not a replacement for whatever the
provider firewall is currently doing.**
Alternative considered (this change's original plan): explicitly widen the
Linode Cloud Firewall's rule(s) to source-unrestricted once the host
became the enforcement point, on the reasoning that a stale,
manually-maintained provider allowlist drifting from the host's automated
one creates false confidence that the provider layer is current when it
may not be. Rejected per explicit operator direction: the provider-side
restriction was never actually applied on the real infrastructure, and
this change does not attempt to implement, verify, or alter it in either
direction — it neither assumes the provider firewall is currently
restricted nor requires it to become unrestricted. The host `ufw` layer
stands on its own as a complete, correctly-scoped restriction regardless
of the provider firewall's state, so no coordination between the two
layers is required by this change, and `302-cloudflare-edge.md`'s existing
provider-side procedure is left exactly as documented.

**Refresh mechanism: a script this repo owns and reviews, installed as a
`systemd` service/timer, not an installed third-party package (e.g. an
`apt`/`snap` package, or running the upstream `drvy/ufw-cloudflare` script
unmodified via its own install method) and not a `cron` job.**
`scripts/update-cloudflare-ufw.sh` is tracked and reviewable in the same PR
process as everything else in this repo, matches the project's existing
"Markdown documentation and Bash helper... scripts" artifact style, and —
unlike installing a third-party package or running an upstream script
as-is — lets this project add the validation, fail-safe, port
configurability, and designated-IP behavior described elsewhere in this
section without forking and maintaining a separate upstream dependency.
`systemd` (timer + service) is used instead of `cron` because the host
already relies on `systemd` units for `unattended-upgrades`
(`apt-daily-upgrade.timer`,
[601-maintenance.md](../../../docs/601-maintenance.md#61-ubuntu-unattended-security-updates))
and Tailscale, so this keeps one consistent mechanism for "things that run
unattended on this host" with built-in logging via `journalctl` — no new
log-handling story is needed.

**Idempotent replace of a tagged rule block, not a full `ufw reset`.**
The script deletes only the `ufw` rules it previously added (identified by
a fixed comment tag, e.g. `cloudflare-ufw-sync`, independent of which
ports are currently configured, and covering both Cloudflare-sourced and
designated-IP rules) and re-adds the current set, rather than resetting
all `ufw` rules and re-applying the entire ruleset from scratch. This
avoids any window where SSH/Kubernetes-API rules or `ufw`'s default
policies are absent, and avoids a dependency on the script also knowing
about rules it doesn't own — including when the configured port set or
designated-IP list itself changes, since the tag, not the port or address,
is what scopes the script's ownership.

**The install procedure removes the pre-existing unrestricted `ufw allow
443/tcp` rule from `301-hardening-bootstrap.md` §4 once the tagged rules
are confirmed present — the script itself never touches it.**
This is a correctness requirement, not a style choice: `ufw` (like the
underlying `iptables`/`nftables` it configures) permits a packet if *any*
`ALLOW` rule matches it, regardless of how many narrower `ALLOW` rules also
exist. Adding Cloudflare/designated-IP-scoped allow rules alongside the
original bootstrap's unrestricted `sudo ufw allow 443/tcp` would restrict
nothing — the broad rule keeps admitting every source on its own. Because
the script only ever adds, removes, or replaces rules carrying its own
comment tag (per the "Idempotent replace" decision above), it cannot safely
delete that untagged, hand-added bootstrap rule itself — doing so from
inside the script would mean the script also has to recognize and manage a
rule it didn't create, contradicting the scoped-ownership property that
makes its idempotent replace safe. Instead, `301-hardening-bootstrap.md`'s
install sequence documents removing the untagged rule as one explicit,
human-run step, ordered *after* the tagged rules are confirmed present
(`sudo ufw status numbered` shows the `cloudflare-ufw-sync` entries) so
there is no window where `443` briefly has no matching allow rule for
Cloudflare traffic at all.

**Validation before apply; keep last-known-good on failure.**
For the Cloudflare-sourced portion, the script fetches both
`https://www.cloudflare.com/ips-v4` and `.../ips-v6`, checks the response
is non-empty and every line matches a CIDR shape, and only then swaps that
part of the rule block; if either fetch fails or validation fails, the
script exits non-zero without touching the Cloudflare-sourced rules, so
the existing rules (from the last successful run, or from the operator's
initial manual setup) remain in force. The same CIDR-shape validation
applies to every entry in `DESIGNATED_IPS`, but on the local-config
portion a validation failure blocks the whole run (rather than falling
back to a "last-known-good" designated-IP set) — see the designated-IP
decision above for why recompute-on-every-run, rather than
fetch-and-fall-back, is the right posture for locally-sourced
configuration. This is the same "fail without narrowing or widening
access" posture already used for the Linode Cloud Firewall recovery
procedure.

**Daily schedule, matching `apt-daily-upgrade.timer`'s cadence.**
Cloudflare's ranges change infrequently, but a daily check is cheap (two
plain-text HTTP fetches, plus a local file read for designated IPs) and
bounds the worst-case staleness far tighter than the current
quarterly-or-ad-hoc manual review of the provider firewall (which remains
unaffected and unautomated by this change), without adding an
operationally distinct schedule for the operator to reason about alongside
the existing daily unattended-upgrades timer.

## Risks / Trade-offs

- **[Risk] Cloudflare's IP-range endpoints become unreachable or
  rate-limit the host** → Mitigation: fail-safe design keeps
  last-known-good Cloudflare rules; designated-IP rules are unaffected
  since they don't depend on the fetch; the operator still has Tailscale
  SSH and Lish/Glish console access regardless of `443` state, so this can
  never cause an access lockout, only degraded public HTTPS reachability,
  which is directly observable (`curl` from outside the tailnet) and
  diagnosable via `journalctl -u update-cloudflare-ufw`.
- **[Risk] A mistyped or overly broad entry in `DESIGNATED_IPS` (e.g.
  `0.0.0.0/0` by accident) silently widens public access far beyond
  intent** → Mitigation: the script applies the same CIDR-shape validation
  to designated IPs as it does to fetched Cloudflare ranges, refusing to
  apply any change (not just skipping the bad entry) if one is malformed;
  the documented verification steps in `301-hardening-bootstrap.md`
  include inspecting the actual `ufw status verbose` output against the
  operator's own configured list, not just trusting the config file's
  intent.
- **[Risk] Script or timer silently stops running** (e.g. a `systemd` unit
  disabled after an OS upgrade) → Mitigation: verification steps in
  `301-hardening-bootstrap.md` include checking `systemctl status
  update-cloudflare-ufw.timer` and the rule block's age; this is a manual
  periodic check, same posture as the existing unattended-upgrades
  verification in `601-maintenance.md`.
- **[Trade-off] Migration for already-deployed hosts**: since no
  provider-firewall change is part of this design, an operator who already
  completed the original hardening phases only needs to install the new
  host-side script, config file, and systemd units — there is no window
  where public `443` access is affected, since the existing (unrestricted)
  host rule stays in place right up until the new tagged rules are
  applied, and Cloudflare-sourced traffic was already reachable through
  it.

## Migration Plan

1. Create `/etc/default/update-cloudflare-ufw` on the host from the
   tracked `.default.example` template, filling in any designated IPs.
2. Install and enable the script, service, and timer; run the script
   manually once and confirm it adds the tagged Cloudflare + designated-IP
   rule block to `ufw` (verified via `sudo ufw status numbered`). At this
   point the pre-existing unrestricted `443/tcp` rule and the new tagged
   rules coexist, so public HTTPS access is uninterrupted throughout.
3. Only once the tagged rules are confirmed present, remove the original
   unrestricted `sudo ufw allow 443/tcp` rule added in §4's bootstrap
   sequence (`sudo ufw status numbered` to find its rule number, then
   `sudo ufw delete <number>`) — see the "install procedure removes the
   pre-existing unrestricted rule" decision above for why this can't be
   automated by the script itself.
4. Re-run the edge-boundary verification in `302-cloudflare-edge.md`
   (direct-origin requests fail from a non-designated, non-Cloudflare
   source; Cloudflare-proxied requests succeed; a request from a
   configured designated IP, if any, succeeds directly) to confirm the
   host now enforces a restriction it previously did not.

No provider-firewall step is part of this migration; the Linode Cloud
Firewall is untouched throughout.

**Rollback**: if the host script misbehaves, disable its timer
(`systemctl disable --now update-cloudflare-ufw.timer`) and either run the
script's `--purge` flag to remove its managed rules, or manually restore a
known-good `ufw` rule set (documented in `301-hardening-bootstrap.md`) —
both using only Tailscale SSH or the Lish/Glish console. Since the
provider firewall is untouched throughout, there is no provider-side
rollback step.

## Open Questions

- Should the script also emit a metric/notification (beyond `journalctl`)
  on repeated failure, given this project has no monitoring stack
  (Prometheus/Grafana are explicitly out of scope per
  `101-architecture.md`)? Default answer for this change: no — rely on the
  same "operator checks logs/status periodically" posture already used for
  unattended-upgrades, and revisit only if a monitoring stack is ever
  added.
- Exact daily run time: align with or offset from `apt-daily-upgrade.timer`'s
  randomized window? Default answer: use `systemd`'s own randomized-delay
  support (`RandomizedDelaySec=`) rather than a fixed clock time, consistent
  with how the existing daily APT timer avoids a thundering-herd fixed
  time.
