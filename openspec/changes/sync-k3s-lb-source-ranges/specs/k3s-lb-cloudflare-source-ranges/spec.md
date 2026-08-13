## ADDED Requirements

### Requirement: loadBalancerSourceRanges is the enforcement point for the traefik Service
The `traefik` `Service` in `kube-system` SHALL have `spec.loadBalancerSourceRanges`
set to Cloudflare's current published IPv4 and IPv6 ranges plus any
operator-configured designated static IPs/CIDRs, since K3s's ServiceLB
enforces this field directly and independently of the host `ufw` firewall.

#### Scenario: Direct-origin request outside the allowed ranges is rejected
- **WHEN** a client whose address is neither in Cloudflare's published
  ranges nor in the configured designated-IP allowlist sends a request
  directly to the node's public address on the `traefik` `Service`'s port
- **THEN** the request does not reach Traefik

#### Scenario: Cloudflare-proxied or designated-IP request is accepted
- **WHEN** a client request arrives at the node from a current Cloudflare
  published range, or from a configured designated IP, on the `traefik`
  `Service`'s port
- **THEN** the request reaches Traefik

### Requirement: Generator script never invokes kubectl
`scripts/update-k3s-lb-source-ranges.sh` SHALL NOT invoke `kubectl`,
`k3s kubectl`, `ssh`, `scp`, `sftp`, `rsync`, `tailscale`, `helm`, or
`linode-cli` under any code path. It SHALL only fetch Cloudflare's
published IP-range endpoints, read local configuration, and write local
files.

#### Scenario: Repository validation confirms no prohibited command
- **WHEN** `scripts/validate.sh`'s `PROHIBITED_REMOTE_PATTERN` check runs
  against this script
- **THEN** it finds no match, with no exception or change required to that
  check

### Requirement: Fail-safe on fetch or validation failure
If the script cannot fetch Cloudflare's published ranges, the IPv4 list is
empty, the IPv6 list is empty, or any entry (Cloudflare-sourced or
designated) is not a well-formed CIDR, the script SHALL exit non-zero,
SHALL NOT write or modify the patch file or the local comparison cache,
and SHALL log the specific failure reason.

#### Scenario: One address family's endpoint returns empty
- **WHEN** Cloudflare's IPv4 endpoint returns a non-empty, valid list but
  the IPv6 endpoint returns an empty response (or vice versa)
- **THEN** the script exits non-zero, logs that the IPv6 (or IPv4) list
  was empty, and leaves any previously generated patch file and cache
  untouched

#### Scenario: Designated IP is malformed
- **WHEN** the `DESIGNATED_IPS` value in `/etc/default/update-cloudflare-ufw`
  contains an entry that is not a well-formed CIDR
- **THEN** the script exits non-zero, logs the malformed entry, and
  applies no change to the patch file or cache, even if the Cloudflare
  fetch itself succeeded

### Requirement: Patch generated only when the validated range list changed
The script SHALL compare the newly validated, merged range list against a
local cache recording the list from its own last successful run, and
SHALL write a new Kubernetes JSON merge-patch body only when the list is
valid and differs from the cache. It SHALL communicate the outcome via a
documented exit-code contract distinguishing "no change" from "change
ready to apply" from "failure."

#### Scenario: Re-running with an unchanged range list is a no-op
- **WHEN** the script runs twice in a row and Cloudflare's ranges and the
  designated-IP configuration have not changed between runs
- **THEN** the second run exits with the "no change" code, and does not
  rewrite the patch file

#### Scenario: A changed range list produces a new patch
- **WHEN** Cloudflare's published ranges or the designated-IP configuration
  change between runs
- **THEN** the next run validates successfully, writes an updated patch
  file reflecting the new merged list, updates the local cache, and exits
  with the "change ready" code

### Requirement: Documented unattended apply via systemd
A `systemd` service and timer, documented in `docs/301-hardening-bootstrap.md`
(not tracked as repository files), SHALL run the generator script on a
recurring schedule and, only when the script's exit code signals a change
is ready, apply the generated patch via `sudo k3s kubectl patch svc
traefik -n kube-system --type merge -p '<patch contents>'`. On a "no
change" or failure exit code, the `kubectl patch` command SHALL NOT run.

#### Scenario: Timer applies a ready patch
- **WHEN** the scheduled timer runs and the generator script exits with
  the "change ready" code
- **THEN** the service unit applies the generated patch to the `traefik`
  `Service` and the outcome is recorded in the systemd journal

#### Scenario: Timer skips the patch on no-change or failure
- **WHEN** the scheduled timer runs and the generator script exits with
  the "no change" or a failure code
- **THEN** no `kubectl patch` command runs, and the journal records why

### Requirement: Designated-IP allowlist is shared with the ufw mechanism
The script SHALL read `DESIGNATED_IPS` from the same
`/etc/default/update-cloudflare-ufw` configuration file used by
`sync-cloudflare-ips-ufw`, rather than introducing a second, independently
maintained designated-IP configuration.

#### Scenario: Operator updates the designated-IP allowlist once
- **WHEN** an operator adds or removes an entry in `DESIGNATED_IPS` in
  `/etc/default/update-cloudflare-ufw`
- **THEN** both the `ufw`-based mechanism and this `loadBalancerSourceRanges`
  mechanism reflect the same updated allowlist on their next respective
  runs, with no second file to edit

### Requirement: Manual allowlist changes are made via the configuration file, not the Service
The documentation SHALL state that the only manual change this allowlist
ever needs — adding or removing a custom IP/CIDR — is made by editing
`DESIGNATED_IPS` in `/etc/default/update-cloudflare-ufw` and either
waiting for the next scheduled run or re-running the script manually. It
SHALL NOT present editing the `traefik` `Service`'s
`loadBalancerSourceRanges` directly (via `kubectl edit` or `kubectl
patch`) as a normal way to change the allowlist.

#### Scenario: Operator adds a custom IP
- **WHEN** an operator wants to allow an additional static IP/CIDR through
  to the `traefik` `Service`
- **THEN** the documented procedure is editing `DESIGNATED_IPS` in
  `/etc/default/update-cloudflare-ufw`, not editing the `Service` directly

### Requirement: Documented recovery from local-cache drift
The documentation SHALL describe how an operator forces a full recompute
and reapply — by clearing the local comparison cache — to recover from a
case where the `traefik` `Service`'s live `loadBalancerSourceRanges` was
changed out-of-band (bypassing the configuration-file path above) and no
longer matches what the script's cache believes was last applied. This is
documented as a narrow recovery path, not the normal way to change the
allowlist.

#### Scenario: Operator forces reconciliation after a manual edit
- **WHEN** an operator has manually changed the `traefik` `Service`'s
  `loadBalancerSourceRanges` directly and wants the automated mechanism to
  restore its own computed value
- **THEN** following the documented cache-clear step causes the next run
  to treat the current computed list as changed and reapply it

### Requirement: ufw mechanism documented as insufficient for K3s LoadBalancer Services
`docs/301-hardening-bootstrap.md`'s existing "Automated Cloudflare-only and
designated-IP restriction" subsection (from `sync-cloudflare-ips-ufw`)
SHALL state explicitly that it does not restrict traffic to K3s
`LoadBalancer`-type Services, because ServiceLB's forwarding path bypasses
`ufw`, and SHALL cross-reference the new subsection for that case. The
existing script, its configuration file, and the rest of its
documentation SHALL remain unchanged and valid for any future host-bound
service not fronted by K3s's ServiceLB.

#### Scenario: Reader checks the ufw section's scope
- **WHEN** a reader reviews the existing `ufw`-based subsection after this
  change is applied
- **THEN** it explicitly states its restriction does not cover K3s
  `LoadBalancer` Services and points to the new subsection for that case
