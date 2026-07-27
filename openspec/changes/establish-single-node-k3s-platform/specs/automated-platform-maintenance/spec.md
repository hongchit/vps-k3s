## ADDED Requirements

### Requirement: Ubuntu security updates are automatic
Ubuntu SHALL automatically install security updates and MAY automatically
reboot in a documented maintenance window where portfolio downtime is accepted.
Distribution release upgrades SHALL remain deliberate human operations.

#### Scenario: Security update requires reboot
- **WHEN** an unattended security update requires a reboot
- **THEN** the reboot occurs according to the documented policy and its result is visible in retained logs

### Requirement: K3s follows the stable release channel automatically
The platform SHALL use the K3s system-upgrade-controller with a single-server
Plan, concurrency one, node cordoning, the stable release channel, and a
documented maintenance window.

#### Scenario: Stable K3s update is published
- **WHEN** the stable channel resolves to a newer supported K3s release and the maintenance window opens
- **THEN** the controller schedules one privileged upgrade job for the server

### Requirement: Automated upgrade status and failure handling are documented
The guidance SHALL explain how to inspect Plans and Jobs, verify the node and
system workloads after an upgrade, diagnose failure, and safely uncordon a node
when required.

#### Scenario: K3s upgrade job fails
- **WHEN** the upgrade job fails and leaves the only node cordoned
- **THEN** the operator can identify the failed job and follow documented recovery or uncordon steps

### Requirement: Ordinary workloads do not update implicitly
Headlamp and portfolio workload images or Helm releases SHALL use explicit
versions supplied by their owning guidance or project and SHALL NOT use an
automatic newest-image mechanism.

#### Scenario: Upstream workload image changes
- **WHEN** a new Headlamp, Kestra, PostgreSQL, Prometheus, Grafana, or application image is published
- **THEN** the running workload remains on its selected version until a reviewed deployment change updates it
