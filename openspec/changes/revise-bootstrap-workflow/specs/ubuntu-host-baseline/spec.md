## MODIFIED Requirements

### Requirement: Administrative access is proven before restriction
The guidance SHALL require Lish/Glish console access, a non-root operator
account, verified key-based login, and verified sudo — all performed over
the Lish console, without any public SSH exposure — followed immediately by
Tailscale installation, tagging, ACL configuration, and verified SSH access
over the tailnet, before any SSH or firewall restriction step is applied.
Tailscale setup SHALL be documented as the step directly following operator
account and key verification, strictly before the host firewall or `sshd`
restriction step, so tailnet SSH connectivity is proven while the Lish
console (and, until removed, the original session) is still the only other
access path.

#### Scenario: SSH hardening is applied
- **WHEN** an operator is ready to restrict SSH
- **THEN** the Lish console session, a verified key-authenticated operator
  session, verified sudo, and a verified Tailscale SSH session have already
  all been confirmed working, in that order, with Tailscale verified last
  before restriction

#### Scenario: Tailscale section ordering
- **WHEN** an operator reads the host document from the beginning
- **THEN** the Tailscale installation and verification step appears before
  the SSH/firewall restriction step and is not referenced out of order by an
  earlier checkpoints section

### Requirement: Host security baseline is reproducible
The guidance SHALL cover security updates, optional maintenance-window
reboots, AppArmor verification, local operator timezone configuration, time
synchronization, IPv4 and IPv6 hosts file resolution, persistent bounded
logs, minimal installed services, and host firewall rules compatible with
K3s and covering both IPv4 and IPv6 where the host has a routable IPv6
address.

#### Scenario: Host baseline is verified after reboot
- **WHEN** the operator completes the baseline and reboots the VPS
- **THEN** documented checks confirm updates, AppArmor, logging, Tailscale,
  SSH policy, IPv4 and IPv6 firewall policy, and time synchronization

### Requirement: System timezone and hosts file resolution are configured
The host guidance SHALL instruct the operator to set the system timezone to
the local operator timezone (`timedatectl set-timezone '<OPERATOR_TIMEZONE>'`)
and update `/etc/hosts` with the custom hostname mapped to both the IPv4
address and, if present, the routable IPv6 address, to prevent loopback and
`sudo` resolution warnings.

#### Scenario: Timezone and hosts file configuration
- **WHEN** the operator performs host baseline configuration
- **THEN** the local operator timezone is set via `timedatectl` and
  `/etc/hosts` contains a static mapping for the custom hostname on both
  address families the host actually has

## ADDED Requirements

### Requirement: Initial hardening uses the Lish console, not public SSH
The guidance SHALL perform every bootstrap step that precedes verified
Tailscale access (patching, hostname, timezone, operator account creation,
key installation, service audit) over the Linode Lish console. No step in
this sequence SHALL depend on, or instruct the operator to create, a public
inbound SSH firewall rule.

#### Scenario: Operator has no public SSH rule available
- **WHEN** an operator follows the bootstrap sequence with the provider
  firewall attached and default-deny for SSH
- **THEN** every step up to and including Tailscale verification completes
  successfully using only the Lish console session

### Requirement: Operator commands are paired with inline verification
Every command a numbered step instructs the operator to run SHALL be
followed, within that same step, by a verification command (or explicit
inspection instruction) and its expected result — not deferred solely to a
separate end-of-document verification section.

#### Scenario: A configuration step is documented
- **WHEN** a numbered step instructs the operator to run a command that
  changes host state (for example, installing a package, changing a
  service's configuration, or applying a firewall rule)
- **THEN** the same step also shows the verification command to run and the
  expected output or status that confirms the change succeeded
