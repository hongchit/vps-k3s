## Context

`sync-cloudflare-ips-ufw` correctly restricts `ufw`-filtered traffic to
Cloudflare's ranges plus a designated-IP allowlist. It does not, however,
restrict traffic to the `traefik` `Service` K3s installs by default: that
`Service` is `type: LoadBalancer`, and on a K3s cluster with no external
cloud load balancer, K3s's own ServiceLB (formerly klipper-lb) implements
it by running a small proxy that forwards each of the `Service`'s ports
from every node directly to the `Service`'s backing pod(s). That
forwarding path operates beneath/alongside `ufw`'s filter rules rather
than through them, so a `ufw` allow-list scoped to `443/tcp` does not
actually gate traffic that ServiceLB is independently forwarding to
Traefik. The operator has confirmed this empirically: direct public access
to the node on `443` remains possible with the `ufw` restriction correctly
applied.

Kubernetes gives `LoadBalancer`-type Services a dedicated field for this
exact purpose: `spec.loadBalancerSourceRanges`. ServiceLB reads and
enforces it when generating its own forwarding rules, making it the
correct, K3s-native enforcement point for this platform's one
`LoadBalancer` `Service` — independent of whatever `ufw` is or isn't
doing.

Separately, this repository has an explicit, machine-enforced rule
(`scripts/validate.sh`'s `PROHIBITED_REMOTE_PATTERN` check) that no
tracked script may invoke `kubectl` (grouped with `ssh`, `linode-cli`,
`tailscale`, `helm` — every credentialed control-plane interface this
project has ever touched). Unlike `ufw`, which `sync-cloudflare-ips-ufw`
was deliberately allowed to automate, `kubectl` has never had that
exception: every `kubectl` command in this repository's docs today is an
explicit, human-run step (Origin CA Secret creation, workload deploys,
etc.), never `systemd`-scheduled. The operator has decided this change
should still fully automate the patch via `systemd` — the resolution
below is how that's done without weakening `scripts/validate.sh`'s
existing guardrail or hiding a `kubectl` call inside a tracked script.

## Goals / Non-Goals

**Goals:**

- Make `spec.loadBalancerSourceRanges` on the `traefik` `Service` the real
  enforcement point for "public web traffic reaching Traefik only from
  Cloudflare's current ranges or a designated-IP allowlist" — closing the
  gap `sync-cloudflare-ips-ufw` cannot close for this specific `Service`.
- Reuse the existing designated-IP allowlist
  (`/etc/default/update-cloudflare-ufw`'s `DESIGNATED_IPS`) as the single
  source of truth shared with `sync-cloudflare-ips-ufw`, so an operator
  updates one file and both enforcement mechanisms stay consistent.
- Keep the tracked script itself free of any `kubectl` invocation, so
  `scripts/validate.sh`'s existing prohibition needs no change and no
  exception.
- Fail safe: an unreachable or invalid Cloudflare response must never
  result in a patch being applied — the last-known-good
  `loadBalancerSourceRanges` (from the last successful run) stays in
  force, and the failure is logged.
- Avoid unnecessary API churn: only actually run `kubectl patch` when the
  computed range list has validated successfully *and* changed from the
  last run.
- Document the recovery path for the one real limitation this design
  accepts (see Risks/Trade-offs): the comparison is against a local cache,
  not live cluster state, since the script cannot query the cluster
  either.
- Leave `sync-cloudflare-ips-ufw` fully intact, documented as the correct
  mechanism for any future service not fronted by K3s's ServiceLB, with
  its scope limitation for `LoadBalancer` Services now explicitly stated.

**Non-Goals:**

- Weakening or special-casing `scripts/validate.sh`'s `PROHIBITED_REMOTE_PATTERN`
  check to permit `kubectl` in tracked scripts. The generator script stays
  entirely `kubectl`-free; only documented (non-tracked-script) content —
  the `systemd` unit's `ExecStart` — invokes `kubectl`, the same category
  of content as every existing documented `kubectl apply`/`create secret`
  command in this repo's docs, just chained to a daily timer instead of a
  one-off human step.
- Replacing K3s's ServiceLB with MetalLB or a cloud load balancer — out of
  scope for this single-node platform.
- Restricting per-port source ranges (e.g. different ranges for `80` vs
  `443`). `loadBalancerSourceRanges` is a single field on the `Service`
  and applies uniformly to every port the `Service` exposes; this is a
  Kubernetes API constraint, not a choice this design makes.
- Detecting or reconciling manual, out-of-band edits to the `Service`'s
  `loadBalancerSourceRanges` (see Risks/Trade-offs) — a documented,
  operator-triggered cache-clear is the accepted mitigation, not automatic
  drift detection.
- Dual-stack Kubernetes networking configuration. The generated range list
  includes both Cloudflare's IPv4 and IPv6 ranges (matching
  `sync-cloudflare-ips-ufw`'s behavior) because that's the safer, more
  complete default, but whether K3s's default single-stack Service
  networking actually enforces the IPv6 entries against IPv6 traffic
  reaching the node is not verified by this design — flagged as an
  operator verification step, not asserted as working.

## Decisions

**The generator script never calls `kubectl`; the actual `kubectl patch`
lives only in the documented `systemd` service's `ExecStart`.**
Alternative considered: call `kubectl patch` directly from
`scripts/update-k3s-lb-source-ranges.sh`, matching how
`update-cloudflare-ufw.sh` calls `ufw` directly. Rejected — `ufw` was a
deliberate, narrow exception this project made for host-local firewall
state; `kubectl` was never extended that exception, and
`scripts/validate.sh` enforces this today via a hard grep check. Splitting
the generator (pure local file I/O, fully compliant with the existing
guardrail, needs no change to `validate.sh`) from the apply step (a
documented shell one-liner in the `systemd` unit's `ExecStart`, the same
category of content as every other documented `kubectl` command in this
repo) achieves full automation — per the operator's explicit choice — without
eroding or carving a special case into an existing, working safety check.

**"Compare" is against a local cache file from the script's own last
successful run, not the `Service`'s live state.**
Alternative considered: have the script run `kubectl get svc traefik -o
jsonpath=...` to read the live `loadBalancerSourceRanges` and diff against
that. Rejected for the same reason the patch itself isn't called from the
script — `kubectl get` is still `kubectl`, still prohibited in a tracked
script. A local cache (`/var/lib/update-k3s-lb-source-ranges/current-ranges.txt`)
recording the last list the script itself computed and successfully wrote
a patch for is sufficient to satisfy "don't patch when nothing changed"
without needing live cluster read access. The accepted limitation — this
cache can drift from the `Service`'s actual live value if something else
edits it out-of-band — is mitigated primarily by removing the reason an
operator would ever want to do that: the only manual change this
allowlist ever needs is adding or removing a custom IP/CIDR, and that path
already exists — `DESIGNATED_IPS` in `/etc/default/update-cloudflare-ufw`
(see the next decision). The documentation directs operators there for
any custom-IP change, never at a direct `kubectl edit`/`kubectl patch` of
the `Service`. A cache-clear-to-force-recompute step is still documented
as a narrow recovery path for the case where the `Service` was changed
out-of-band anyway (see Risks/Trade-offs and Migration Plan), but it is
positioned as recovery from bypassing the intended path, not as the normal
way to make a change.

**Reuse `/etc/default/update-cloudflare-ufw`'s `DESIGNATED_IPS` rather
than introducing a second configuration file.**
Alternative considered: give this script its own
`/etc/default/update-k3s-lb-source-ranges` file. Rejected — the designated
IPs are conceptually one allowlist enforced in two places; a second config
file risks the two mechanisms silently drifting (an IP added to one but
not the other). `PORTS` from that file is not used by this script — a
`Service`'s `loadBalancerSourceRanges` applies to every port it exposes,
so there is no per-port configuration for this mechanism to read.

**The `Service` name (`traefik`) and namespace (`kube-system`) are
hardcoded constants in the script, not configurable.**
Alternative considered: make them operator-configurable, matching the
port/IP configurability elsewhere in this project. Rejected as unnecessary
surface — this single-node platform has exactly one bundled `LoadBalancer`
`Service`, K3s's own Traefik, always at this name and namespace; adding
configurability for a value that never varies is complexity with no
present benefit.

**Exit-code contract between the generator script and the `systemd`
`ExecStart` wrapper**: `0` = ran successfully, nothing changed (skip the
patch); `2` = ran successfully, a new validated patch is ready at the
fixed path (apply it); any other non-zero = failure (skip the patch, the
script has already logged why).
Alternative considered: have the script always attempt to write a patch
file and let the wrapper `kubectl patch` unconditionally on every success.
Rejected — this would re-apply an identical patch daily, adding needless
API-server writes (each merge patch still bumps the `Service`'s
`resourceVersion` even when the content is unchanged) and journal noise
that would make a *real* change harder to spot in the logs. The three-way
exit code makes "nothing to do" an explicit, silent-to-the-cluster outcome
distinct from both success-with-change and failure.

**Validate IPv4 and IPv6 lists non-empty separately, not just the combined
list, unlike `update-cloudflare-ufw.sh`'s combined check.**
This is a small, deliberate improvement over the existing script's
validation, requested explicitly for this mechanism: a response where one
family's endpoint returns an empty body but the other doesn't would pass a
combined non-empty check but silently drop protection for that address
family. Checking each list's non-emptiness independently catches that
case. (`update-cloudflare-ufw.sh` is left as-is per this change's
scope — see proposal.md's Impact.)

**Documentation placement: a new subsection in
`docs/301-hardening-bootstrap.md`, immediately after the existing
"Automated Cloudflare-only and designated-IP restriction" subsection, not
a new file.**
Alternative considered: a new numbered doc (e.g. a `4xx` cluster-layer
file, since this mechanism touches the Kubernetes API rather than the host
firewall). Rejected — the two mechanisms are close enough in purpose
("keep the public web-traffic source allowlist current") and share enough
setup context (same Cloudflare endpoints, same designated-IP config file)
that a reader benefits from finding them adjacent, with the existing
subsection's new scope-limitation note directly cross-referencing forward
to this one. `301`'s "Host firewall" section header still technically
covers this loosely (it's the section where public-port access control
lives), and splitting to a new file would separate two mechanisms an
operator needs to reason about together.

## Risks / Trade-offs

- **[Risk, explicitly accepted by the operator] First unattended,
  repo-documented `kubectl`-mutating automation in this project** →
  Mitigation: the blast radius is narrow and specific —
  `loadBalancerSourceRanges` on one `Service`, never any other field or
  resource; the generator's fail-safe design means a bad Cloudflare
  response never reaches the apply step; and recovery uses the same
  Tailscale SSH / Lish path as every other recovery procedure in this
  repo (a human can always `kubectl patch` or `kubectl edit` the `Service`
  back to a known-good value regardless of what the timer does next).
- **[Risk] Local-cache comparison can drift from the `Service`'s actual
  live state** (e.g. an operator manually edits
  `loadBalancerSourceRanges`, and the next scheduled run sees "no change"
  against its own cache and does nothing) → Primary mitigation: this
  scenario shouldn't arise in normal operation, because the only manual
  change this allowlist ever needs — adding or removing a custom IP/CIDR —
  already has a supported path that doesn't touch the `Service` directly:
  edit `DESIGNATED_IPS` in `/etc/default/update-cloudflare-ufw`, then
  either wait for the next scheduled run or re-run
  `update-k3s-lb-source-ranges.sh` manually. The documentation states this
  explicitly and does not present `kubectl edit`/`kubectl patch` of the
  `Service` as a normal way to make a change. Secondary mitigation, for
  the case an operator (or something else) edits the `Service` directly
  anyway: a documented recovery step — clear the local cache
  (`sudo rm -f /var/lib/update-k3s-lb-source-ranges/current-ranges.txt`)
  to force the next run to treat the script's own computed list as changed
  and reapply it, restoring the script as the source of truth.
- **[Risk] `loadBalancerSourceRanges` applies to every port the `Service`
  exposes, not just `443`** → Accepted, not mitigated: if the `traefik`
  `Service` is later given a `80/tcp` listener (e.g. for an HTTP→HTTPS
  redirect), the same Cloudflare+designated-IP restriction applies to it
  automatically, which matches this platform's actual intent (no
  independent, differently-scoped exposure per port) rather than working
  around it.
- **[Trade-off] IPv6 enforcement behavior under K3s's default (likely
  single-stack) Service networking is not verified by this design** →
  Documented as an explicit operator verification step in the new doc
  subsection rather than asserted; if IPv6 traffic is found to bypass this
  mechanism, the host `ufw` restriction (`sync-cloudflare-ips-ufw`) still
  applies at the packet level for non-ServiceLB-forwarded paths, though
  not for ServiceLB-forwarded ones per this change's own motivating gap —
  a residual risk explicitly called out, not silently assumed solved.

## Migration Plan

1. Deploy `scripts/update-k3s-lb-source-ranges.sh` to the host (same
   no-git deployment pattern as `sync-cloudflare-ips-ufw`).
2. Run it manually once; confirm it produces a patch file (first run has
   no cache, so it always has "something to apply").
3. Apply that first patch manually
   (`sudo k3s kubectl patch svc traefik -n kube-system --type merge -p
   "$(cat /var/lib/update-k3s-lb-source-ranges/patch.json)"`) and verify
   with `sudo k3s kubectl get svc traefik -n kube-system -o
   jsonpath='{.spec.loadBalancerSourceRanges}'` before enabling the timer,
   so the operator observes the mechanism working at least once under
   direct control.
4. Verify the ServiceLB-bypass gap is actually closed: repeat the
   direct-origin-should-fail check from `302-cloudflare-edge.md` §3 (now
   expected to fail for real, closing the gap this change exists to
   close), and confirm Cloudflare-proxied and any designated-IP-sourced
   requests still succeed.
5. Install and enable the `systemd` service and timer for ongoing
   unattended refresh.

**Rollback**: disable the timer
(`sudo systemctl disable --now update-k3s-lb-source-ranges.timer`) and
either clear `loadBalancerSourceRanges` entirely
(`sudo k3s kubectl patch svc traefik -n kube-system --type merge -p
'{"spec":{"loadBalancerSourceRanges":null}}'`, restoring fully open
access — an explicit, deliberate step, not a silent fallback) or restore a
specific known-good list the same way. Both use only Tailscale SSH or
Lish/Glish, matching every other recovery procedure in this repository.
