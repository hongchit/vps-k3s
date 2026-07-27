## ADDED Requirements

### Requirement: Host guidance targets Ubuntu 26.04 LTS
All new host bootstrap and hardening guidance SHALL consistently identify
Ubuntu Server 26.04 LTS as the target and SHALL record the date on which
operational instructions were checked against primary sources.

#### Scenario: Operator selects the image
- **WHEN** an operator follows the provisioning prerequisites
- **THEN** the documented image target is Ubuntu Server 26.04 LTS without conflicting release references

### Requirement: Administrative access is proven before restriction
The guidance SHALL require provider-console access, a retained current session,
a non-root operator, verified key-based login, verified sudo, and verified
Tailscale access before disabling password or public SSH access.

#### Scenario: SSH hardening is applied
- **WHEN** an operator is ready to restrict SSH
- **THEN** a second tested administration path and provider-console recovery have already been confirmed

### Requirement: VPS cannot initiate access to operator devices
The Tailscale policy SHALL allow authorized operator devices to initiate
administrative connections to the VPS and SHALL deny the VPS general
reachability to operator devices.

#### Scenario: VPS initiates a tailnet connection
- **WHEN** the VPS attempts to connect to a service on an operator device
- **THEN** the tailnet access policy denies the connection unless a future narrowly scoped exception is explicitly documented

### Requirement: Host security baseline is reproducible
The guidance SHALL cover security updates, optional maintenance-window reboots,
AppArmor verification, local operator timezone configuration, time synchronization,
hosts file resolution, persistent bounded logs, minimal installed services, and
host firewall rules compatible with K3s.

#### Scenario: Host baseline is verified after reboot
- **WHEN** the operator completes the baseline and reboots the VPS
- **THEN** documented checks confirm updates, AppArmor, logging, Tailscale, SSH policy, firewall policy, and time synchronization

### Requirement: System timezone and hosts file resolution are configured
The host guidance SHALL instruct the operator to set the system timezone to the local operator timezone (`timedatectl set-timezone '<OPERATOR_TIMEZONE>'`) and update `/etc/hosts` with the custom hostname to prevent loopback and `sudo` resolution warnings.

#### Scenario: Timezone and hosts file configuration
- **WHEN** the operator performs host baseline configuration
- **THEN** the local operator timezone is set via `timedatectl` and `/etc/hosts` contains static mapping for the custom hostname
