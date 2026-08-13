## ADDED Requirements

### Requirement: Host firewall enforces Cloudflare-only and designated-IP web traffic
The host `ufw` firewall SHALL restrict inbound traffic on each configured
public web port (`443/tcp` by default, and `80/tcp` when the operator has
enabled it) to Cloudflare's current published IPv4 and IPv6 ranges, plus
any operator-configured designated static IPs/CIDRs. This enforcement is
independent of, and makes no assumption about, the Linode Cloud Firewall's
configuration. Ports not explicitly configured (including SSH `22/tcp` and
the Kubernetes API `6443/tcp`, which stay `tailscale0`-scoped) SHALL NOT be
affected by this enforcement.

#### Scenario: Direct-origin request outside Cloudflare's ranges and the designated-IP allowlist is rejected
- **WHEN** a client whose address is neither in Cloudflare's published
  ranges nor in the configured `DESIGNATED_IPS` list sends a request
  directly to the origin's public IPv4 or IPv6 address on a configured
  port
- **THEN** the host firewall drops or refuses the connection before it
  reaches Traefik

#### Scenario: Cloudflare-proxied request is accepted
- **WHEN** a client request is proxied through Cloudflare and arrives at the
  origin from a current Cloudflare published range on a configured port
- **THEN** the host firewall permits the connection through to Traefik on
  that port

#### Scenario: Designated-IP request is accepted directly
- **WHEN** a client request arrives at the origin's public address, from an
  address listed in the configured `DESIGNATED_IPS`, on a configured port
- **THEN** the host firewall permits the connection through to Traefik on
  that port, without the request needing to be proxied through Cloudflare

#### Scenario: Tailscale access bypasses this restriction entirely
- **WHEN** an operator device connects to the host over Tailscale on
  `22/tcp` (SSH) or `6443/tcp` (Kubernetes API)
- **THEN** the connection succeeds regardless of whether the source is a
  Cloudflare range or a designated IP, because those ports are reachable
  only on the `tailscale0` interface and are never subject to the
  restriction this capability manages

### Requirement: Automated Cloudflare range refresh
A host-resident script SHALL fetch Cloudflare's current published IPv4 and
IPv6 ranges from Cloudflare's plain-text IP-range endpoints and update the
`ufw` rule set to match, without requiring any stored cloud-provider API
credential on the host.

#### Scenario: Successful scheduled refresh
- **WHEN** the refresh script runs and successfully fetches both the IPv4
  and IPv6 range lists
- **THEN** it replaces the host's Cloudflare-sourced allow rules for the
  configured ports with the freshly fetched ranges and exits successfully

#### Scenario: Refresh runs without a stored provider credential
- **WHEN** the refresh script executes on the host
- **THEN** it completes without reading or requiring any Linode (or other
  cloud provider) API token, consistent with this project's policy of
  keeping provider credentials outside the host

### Requirement: Designated static IP allowlist
The refresh script SHALL support a configurable allowlist of static
IPs/CIDRs — "designated IPs" — that are always permitted on the configured
ports independent of Cloudflare's published ranges, sourced from
`DESIGNATED_IPS=` (space-separated, default empty) in the host-local
configuration file described below. Each configured entry SHALL be
validated as a well-formed IPv4 or IPv6 CIDR before being applied; if any
entry is malformed, the script SHALL exit non-zero without applying any
change, leaving prior rules untouched. Designated-IP rules SHALL be
recomputed and re-applied on every script run regardless of whether the
Cloudflare range fetch succeeds, since they depend only on local
configuration, not on network access.

#### Scenario: Operator adds a designated IP
- **WHEN** an operator adds a CIDR to `DESIGNATED_IPS` in
  `/etc/default/update-cloudflare-ufw` and re-runs the script
- **THEN** a `ufw` allow rule for that CIDR on the configured ports is
  added, tagged consistently with the script's other managed rules

#### Scenario: Malformed designated IP is rejected
- **WHEN** `DESIGNATED_IPS` contains an entry that is not a well-formed
  IPv4 or IPv6 CIDR
- **THEN** the script exits non-zero, logs the validation failure, and
  applies no change to the `ufw` rule set, including leaving prior
  designated-IP rules untouched

#### Scenario: Designated-IP rules persist through a Cloudflare fetch failure
- **WHEN** the Cloudflare range fetch fails but `DESIGNATED_IPS` is
  successfully validated
- **THEN** the script still applies (or re-applies) the designated-IP
  rules, even though the Cloudflare-sourced rules fall back to their
  last-known-good state

### Requirement: Designated-IP configuration follows Ubuntu convention and stays outside Git
The port set and designated-IP allowlist SHALL be read from a host-local
configuration file at `/etc/default/update-cloudflare-ufw`, following this
platform's conventional Ubuntu pattern for a service's shell-sourced
configuration (the same pattern as `/etc/default/ufw`). The real file,
containing any actual designated IP addresses, SHALL NOT be a tracked file
in this repository, consistent with `secrets.md`'s requirement that real
IP addresses stay outside Git. This repository SHALL track only a
placeholder template (`scripts/update-cloudflare-ufw.default.example`)
using documentation-range example values, which the operator copies to
`/etc/default/update-cloudflare-ufw` on the host and edits in place. If the
configuration file is absent, the script SHALL fall back to `PORTS="443"`
and an empty designated-IP list rather than failing.

#### Scenario: Reader checks the repository for real IP addresses
- **WHEN** a reader inspects this repository's tracked files after this
  change is applied
- **THEN** no real IP address appears anywhere — only the placeholder
  template with documentation-range (e.g. RFC 5737) example values, and
  the script itself, which contains no hardcoded IPs

#### Scenario: Script runs with no configuration file present
- **WHEN** the refresh script runs on a host where
  `/etc/default/update-cloudflare-ufw` does not exist
- **THEN** it manages Cloudflare-sourced allow rules for `443/tcp` only,
  with no designated-IP rules, and does not fail solely because the file
  is missing

### Requirement: Idempotent, scoped rule replacement
The refresh script SHALL only add, remove, or modify the `ufw` rules it
previously created for Cloudflare-sourced and designated-IP access on the
configured ports, identified by a fixed, consistent rule comment/tag that
is independent of which ports or designated IPs are currently configured.
It SHALL NOT modify, remove, or otherwise affect unrelated `ufw` rules,
including the `tailscale0`-scoped SSH (`22/tcp`) and Kubernetes API
(`6443/tcp`) rules, or `ufw`'s default policies.

#### Scenario: Re-running the refresh with unchanged inputs is a no-op
- **WHEN** the refresh script runs twice in a row and Cloudflare's
  published ranges, the configured ports, and the designated-IP list have
  not changed between runs
- **THEN** the resulting `ufw` rule set for the configured ports is
  identical after both runs, and no duplicate rules are created

#### Scenario: Unrelated rules are untouched
- **WHEN** the refresh script runs and successfully updates the managed
  rules for the configured ports
- **THEN** the `tailscale0`-scoped `22/tcp` and `6443/tcp` allow rules are
  present and unchanged before and after the run

### Requirement: Fail-safe behavior on Cloudflare fetch or validation failure
If the refresh script cannot fetch Cloudflare's published ranges, or the
fetched data fails validation (empty response, or any line that is not a
well-formed IPv4 or IPv6 CIDR), the script SHALL exit with a non-zero
status, SHALL leave the existing Cloudflare-sourced `ufw` rules
unmodified, and SHALL NOT open any configured port to all sources or
remove the existing Cloudflare-sourced allow rules.

#### Scenario: Cloudflare's IP-range endpoint is unreachable
- **WHEN** the refresh script cannot reach Cloudflare's IP-range endpoints
  (network failure, non-2xx response, or timeout)
- **THEN** the script exits non-zero, logs the failure, and the host's
  previously-applied Cloudflare-sourced `ufw` rules for the configured
  ports remain exactly as they were before the run

#### Scenario: Fetched data fails validation
- **WHEN** the refresh script receives a response that is empty or contains
  a line that does not match a valid IPv4 or IPv6 CIDR
- **THEN** the script exits non-zero, logs the validation failure, and does
  not apply any change to the Cloudflare-sourced portion of the `ufw` rule
  set

### Requirement: Configurable exposed port set
The refresh script SHALL manage a configurable set of ports, sourced from
`PORTS=` in `/etc/default/update-cloudflare-ufw`, rather than a single
hardcoded port. The operator SHALL be able to change which ports are
restricted by editing that one value, without modifying the script's
logic. The default configuration SHALL restrict only `443/tcp`, matching
the ports actually exposed at the time this capability is introduced.

#### Scenario: Default run manages HTTPS only
- **WHEN** the refresh script runs with its default port configuration
- **THEN** it creates or maintains the managed allow rules for `443/tcp`
  only, for both IPv4 and IPv6

#### Scenario: Operator enables HTTP alongside HTTPS
- **WHEN** the operator adds `80` to `PORTS` in
  `/etc/default/update-cloudflare-ufw` and re-runs the script
- **THEN** the script creates managed allow rules for `80/tcp` in addition
  to the existing `443/tcp` rules, without requiring any change to the
  script itself

#### Scenario: Operator disables a previously-enabled port
- **WHEN** the operator removes `80` from `PORTS` and re-runs the script
- **THEN** the previously-created `80/tcp` managed allow rules are removed
  while the `443/tcp` rules remain in place

### Requirement: No-git deployment
The refresh script and its configuration template SHALL be deployable to
the host as self-contained files, with no dependency on `git` or a clone
of this repository being present on the host. The script's only runtime
dependencies SHALL be tools already present on the hardened host (`bash`,
`curl`, `ufw`).

#### Scenario: Deployment via copy over the existing administrative path
- **WHEN** an operator copies the script and configuration template to the
  host using `scp` or `rsync` over the established Tailscale SSH path
- **THEN** the script installs and runs correctly with no `git`
  installation or repository clone required on the host

#### Scenario: Deployment via console paste
- **WHEN** an operator pastes the script's or configuration template's
  contents into a file on the host through an interactive Tailscale SSH or
  Lish session (for example via a `tee` heredoc) instead of copying a file
- **THEN** the resulting installed files are identical in behavior to ones
  deployed by file copy, with no `git` or repository clone required

### Requirement: Unattended scheduled execution
The refresh script SHALL run automatically on a recurring daily schedule
via a `systemd` service and timer unit, without requiring manual operator
invocation, and its outcome SHALL be recorded in the systemd journal.

#### Scenario: Timer triggers the refresh without operator action
- **WHEN** the `systemd` timer's scheduled interval elapses
- **THEN** the refresh service unit runs the script automatically, with no
  human operator initiating the run

#### Scenario: Run outcome is observable after the fact
- **WHEN** an operator inspects the host after a scheduled run
- **THEN** `journalctl` for the refresh service unit shows whether the most
  recent run succeeded or failed, and `systemctl status` for the timer
  shows the next scheduled run time

### Requirement: Documented verification and recovery
The host firewall verification and recovery procedure SHALL be documented
so an operator can confirm the Cloudflare-and-designated-IP restriction is
active and can recover access if a refresh produces an incorrect rule set,
using only Tailscale SSH or the provider's out-of-band console — never a
public SSH or Kubernetes API rule.

#### Scenario: Operator verifies the boundary after setup or a refresh
- **WHEN** an operator follows the documented verification steps after
  installing the refresh mechanism or after any scheduled run
- **THEN** they can confirm, from a network outside the tailnet, that
  direct origin access on a configured port from a non-Cloudflare,
  non-designated source fails, that Cloudflare-proxied access succeeds,
  that access from a configured designated IP (if any) succeeds directly,
  and that `22`/`6443` remain unreachable publicly

#### Scenario: Operator recovers from a bad rule update
- **WHEN** a refresh (automated or manually triggered) leaves the host with
  an incorrect `ufw` rule set that breaks public HTTPS access
- **THEN** the operator can reach the host via Tailscale SSH or the
  Lish/Glish console and restore a known-good rule set (including via the
  script's `--purge` flag) without needing any public inbound access to
  the host
