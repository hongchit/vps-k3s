## Why

The host-level `ufw` Cloudflare/designated-IP restriction added by
`sync-cloudflare-ips-ufw` is correctly applied, but K3s's default
`LoadBalancer` implementation (ServiceLB, formerly klipper-lb) — which
backs the bundled `traefik` `Service` in `kube-system` — configures its
own kernel-level packet forwarding for that `Service`'s ports, and that
forwarding path bypasses `ufw`'s filtering entirely. The operator has
confirmed public, direct access to the node on `443` remains possible
despite the `ufw` rules being correctly in place: `ufw` is simply not the
layer that gates traffic reaching a `LoadBalancer`-type `Service` under
K3s's default networking.

Kubernetes' native `Service.spec.loadBalancerSourceRanges` field is
honored directly by ServiceLB when it generates its forwarding rules, and
is the correct enforcement point for this platform's one bundled
`LoadBalancer` `Service`. This change adds a second, independent
Cloudflare/designated-IP sync mechanism targeting that field on the
`traefik` `Service`, while leaving `sync-cloudflare-ips-ufw`'s `ufw`-based
mechanism in place, unmodified, as the documented control for any future
service that is *not* fronted by K3s's ServiceLB.

## What Changes

- Add `scripts/update-k3s-lb-source-ranges.sh`: downloads Cloudflare's
  current IPv4/IPv6 ranges, validates them (HTTP success, non-empty IPv4
  list, non-empty IPv6 list, every line a valid CIDR), merges in the
  designated-IP allowlist from the existing
  `/etc/default/update-cloudflare-ufw` configuration file (reusing
  `sync-cloudflare-ips-ufw`'s designated-IP source of truth so the two
  mechanisms' allowlists cannot drift apart), compares the merged list
  against a local cache from the previous successful run, and — only if
  the list validates and has changed — writes a ready-to-apply Kubernetes
  JSON merge-patch body for the `traefik` `Service`'s
  `loadBalancerSourceRanges` field to a fixed local path. The script never
  invokes `kubectl` itself, consistent with this repository's existing
  prohibition on tracked scripts touching the Kubernetes API
  (`scripts/validate.sh`'s `PROHIBITED_REMOTE_PATTERN` check) — it authors
  and validates local files only, exactly like every other tracked script
  in this repository.
- Document a `systemd` service + timer (documented code blocks, not
  tracked files — this repository's existing convention for unattended
  units) whose `ExecStart` chains the generator script with the actual
  `sudo k3s kubectl patch svc traefik -n kube-system --type merge -p
  '<generated JSON>'` call, applying the patch only when the generator's
  documented exit-code contract signals a validated, changed rule set is
  ready, and skipping the patch entirely on any failure or no-change
  outcome. **This is the first unattended, repo-documented automation in
  this project that mutates live Kubernetes cluster state** — every prior
  `kubectl` command in this repository's docs has been an explicitly
  human-run step; this decision, and its mitigations, are recorded in
  `design.md`.
- Document that any manual change to the allowlist — the only kind this
  mechanism ever needs, adding or removing a custom IP/CIDR — is made by
  editing `DESIGNATED_IPS` in `/etc/default/update-cloudflare-ufw`, never
  by editing the `traefik` `Service` directly. Document a narrower
  recovery/reconcile procedure for the case an operator (or something
  else) edits the `Service` out-of-band anyway: force a full
  recompute-and-reapply by clearing the local cache — the comparison step
  is against the script's own last-known-good local cache, not the
  `Service`'s live state, since the script cannot query live cluster state
  either, for the same `kubectl`-prohibition reason.
- Add a scope-limitation note to `docs/301-hardening-bootstrap.md`'s
  existing "Automated Cloudflare-only and designated-IP restriction"
  subsection (from `sync-cloudflare-ips-ufw`), clarifying that it does not
  restrict traffic to K3s `LoadBalancer`-type Services (Traefik included)
  because ServiceLB's forwarding path bypasses `ufw`, and pointing to the
  new section for that case. `sync-cloudflare-ips-ufw`'s script,
  configuration file, and the rest of its documentation are otherwise
  unchanged and remain the documented mechanism for any future host-bound
  service not fronted by K3s's ServiceLB.

## Capabilities

### New Capabilities

- `k3s-lb-cloudflare-source-ranges`: automated, fail-safe synchronization
  of Cloudflare's published IP ranges plus an operator-designated static
  allowlist into the `traefik` `Service`'s `spec.loadBalancerSourceRanges`
  — the enforcement point K3s's ServiceLB actually honors for
  `LoadBalancer`-type Services — including the generator script, its
  validate/compare/fail-safe contract, the documented unattended-apply
  `systemd` units, and the recovery procedure.

### Modified Capabilities

- `cloudflare-ip-ufw-sync`: no functional change; the existing host
  firewall documentation gains a scope-limitation note pointing to the new
  capability for K3s `LoadBalancer` Services.

## Impact

- **New script**: `scripts/update-k3s-lb-source-ranges.sh`, tracked and
  linted by `scripts/validate.sh`, contains no `kubectl`/`ssh`/etc.
  invocation.
- **Documentation**: a new subsection documenting this mechanism, and a
  short scope-limitation note added to the existing `ufw` subsection in
  `docs/301-hardening-bootstrap.md` — see `design.md` for exact placement.
- **Host system**: the new tracked script deployed to `/usr/local/sbin/`,
  a new `systemd` service + timer (documented, not tracked), and a new
  local state directory (`/var/lib/update-k3s-lb-source-ranges/`) — all
  applied by the human operator per docs, over the existing Tailscale SSH
  path.
- **Cluster state**: the `traefik` `Service` in `kube-system` gains a
  `loadBalancerSourceRanges` field, applied via a daily, unattended
  `kubectl patch` — the first such automation in this project. No other
  cluster resource is affected.
- **Out of scope**: changing K3s's ServiceLB implementation itself,
  migrating to a different `LoadBalancer` provider (e.g. MetalLB),
  dual-stack Kubernetes networking configuration, and any change to
  `sync-cloudflare-ips-ufw`'s own script or configuration file format
  beyond being read (not written) by the new script.
