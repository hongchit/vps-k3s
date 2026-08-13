## 1. Generator script

- [x] 1.1 Add `scripts/update-k3s-lb-source-ranges.sh`: sources
      `/etc/default/update-cloudflare-ufw` (if present) for `DESIGNATED_IPS`
      only (not `PORTS`); fetches `https://www.cloudflare.com/ips-v4` and
      `.../ips-v6` separately.
- [x] 1.2 Validate: each fetch's HTTP success independently; the IPv4 list
      is non-empty; the IPv6 list is non-empty (checked separately, not
      combined); every line in both lists and every `DESIGNATED_IPS` entry
      is a well-formed IPv4/IPv6 CIDR. Any failure logs the specific reason
      to stderr, leaves the patch file and cache untouched, and exits
      non-zero.
- [x] 1.3 Merge Cloudflare's IPv4 + IPv6 ranges with the validated
      designated IPs into one deduplicated, deterministically sorted list.
- [x] 1.4 Implement the local-cache compare: read the previous run's list
      from `/var/lib/update-k3s-lb-source-ranges/current-ranges.txt` (if
      present); if the newly computed list is identical, exit `0` (no
      change) without writing a new patch file.
- [x] 1.5 On a validated, changed list: write a Kubernetes JSON merge-patch
      body (`{"spec":{"loadBalancerSourceRanges":[...]}}`) to
      `/var/lib/update-k3s-lb-source-ranges/patch.json`, update
      `current-ranges.txt` to the new list, log the change (count of
      ranges, which changed if feasible), and exit `2`.
- [x] 1.6 Implement the three-way exit-code contract precisely: `0` =
      success, no change; `2` = success, patch ready; any other non-zero =
      failure. Document this contract in the script's header comment.
- [x] 1.7 Confirm the script never invokes `kubectl`, `k3s`, `ssh`, `scp`,
      `sftp`, `rsync`, `tailscale`, `helm`, or `linode-cli` anywhere —
      only `curl` and local file operations.
- [x] 1.8 Run `shellcheck` and `shfmt -d -i 2 -ci` against the new script
      and confirm `scripts/validate.sh` picks it up via its existing glob
      (no change to `validate.sh` expected or allowed).

## 2. Documentation: new subsection

- [x] 2.1 Add a new subsection to `docs/301-hardening-bootstrap.md`,
      immediately after the existing "Automated Cloudflare-only and
      designated-IP restriction" subsection: explain the ServiceLB-bypass
      problem this section exists to close, and that it targets
      `loadBalancerSourceRanges` on the `traefik` `Service` rather than
      `ufw`.
- [x] 2.2 Document deployment of `scripts/update-k3s-lb-source-ranges.sh`
      to the host (same no-git scp/heredoc pattern as the existing `ufw`
      subsection).
- [x] 2.3 Document the first manual run, manual patch application, and
      verification (`kubectl get svc traefik -o
      jsonpath='{.spec.loadBalancerSourceRanges}'`) before enabling the
      timer — so the operator sees the mechanism work under direct control
      at least once.
- [x] 2.4 Draft the `update-k3s-lb-source-ranges.service` unit
      (Type=oneshot) whose `ExecStart` is a shell one-liner: run the
      generator, branch on its exit code, and run
      `sudo k3s kubectl patch svc traefik -n kube-system --type merge -p
      "$(cat /var/lib/update-k3s-lb-source-ranges/patch.json)"` only on
      exit code `2`.
- [x] 2.5 Draft the `update-k3s-lb-source-ranges.timer` unit: daily
      interval, `RandomizedDelaySec=`, `Persistent=true`, matching the
      existing `update-cloudflare-ufw.timer` posture.
- [x] 2.6 Document install steps (script to `/usr/local/sbin/`, state
      directory creation, unit files to `/etc/systemd/system/`,
      `daemon-reload`, `enable --now`).
- [x] 2.7 Document the direct-origin verification step: repeat
      `302-cloudflare-edge.md` §3's direct-origin-should-fail check and
      confirm it now actually fails (closing the gap this change exists to
      close), alongside the existing Cloudflare-proxied-should-succeed
      check and a designated-IP-should-succeed check if one is configured.
- [x] 2.8 Document that any manual allowlist change — adding or removing a
      custom IP/CIDR, the only kind this mechanism ever needs — is made by
      editing `DESIGNATED_IPS` in `/etc/default/update-cloudflare-ufw` and
      either waiting for the next scheduled run or re-running the script
      manually; explicitly state that editing the `traefik` `Service`'s
      `loadBalancerSourceRanges` directly is not the supported way to make
      a change. Separately, document the narrower recovery/reconcile
      procedure for the case the `Service` was edited out-of-band anyway:
      clearing `/var/lib/update-k3s-lb-source-ranges/current-ranges.txt`
      to force a full recompute and reapply; and the rollback procedure
      (disable timer, clear or restore `loadBalancerSourceRanges` via a
      manual `kubectl patch`).
- [x] 2.9 Document an explicit note that IPv6 enforcement behavior under
      this mechanism is not verified by this change and should be checked
      by the operator (per `design.md`'s Risks/Trade-offs), not assumed.

## 3. Documentation: scope-limitation note on the existing ufw section

- [x] 3.1 Edit the existing "Automated Cloudflare-only and designated-IP
      restriction" subsection in `docs/301-hardening-bootstrap.md` (from
      `sync-cloudflare-ips-ufw`) to state explicitly that it does not
      restrict traffic to K3s `LoadBalancer`-type Services (Traefik
      included), because ServiceLB's forwarding path bypasses `ufw`, and
      cross-reference the new subsection (task 2.1) for that case.
- [x] 3.2 Confirm no other edit is made to `sync-cloudflare-ips-ufw`'s
      script, configuration file, or `systemd` units — they remain valid
      as documented for any future host-bound, non-ServiceLB service.

## 4. Verification

- [x] 4.1 Run `scripts/validate.sh` and confirm it passes with the new
      script and doc edits in place, including the
      `PROHIBITED_REMOTE_PATTERN` check finding no match in the new
      script.
- [x] 4.2 Re-read the new subsection top to bottom and confirm an operator
      could go from "ufw restriction in place but ServiceLB still bypasses
      it" to "loadBalancerSourceRanges enforced, verified, and
      unattended-refreshed" using only this section plus its
      cross-references.
- [x] 4.3 Confirm `docs/101-architecture.md`'s non-goals and ownership
      table need no edit — this change operates entirely within the
      "Cluster" layer's existing scope (K3s installation and its bundled
      Traefik `Service`) and does not touch workload-layer content.
