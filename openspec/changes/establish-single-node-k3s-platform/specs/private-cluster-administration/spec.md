## ADDED Requirements

### Requirement: Command-line administration uses private access
The guidance SHALL support kubectl and k9s from an authorized administrative
context over Tailscale without exposing their credentials or the Kubernetes API
publicly.

#### Scenario: Operator opens k9s
- **WHEN** an authorized operator connects through the private administration path
- **THEN** k9s can inspect the cluster using a protected kubeconfig and scoped administrative identity

### Requirement: Headlamp is permanent and private
Headlamp SHALL run continuously in K3s and SHALL be reachable only by authorized
Tailscale clients. It SHALL have no public Cloudflare hostname, public ingress,
or publicly reachable NodePort.

#### Scenario: Authorized Headlamp access
- **WHEN** an authorized tailnet client opens the documented private Headlamp endpoint
- **THEN** the Headlamp interface is available without traversing the public application ingress

#### Scenario: Public Headlamp access
- **WHEN** an Internet client attempts to discover or reach Headlamp
- **THEN** no public DNS or firewall path exposes the service

### Requirement: Headlamp authorization is scoped
Headlamp SHALL use a dedicated Kubernetes service account and SHALL receive only
the permissions required for the documented administrative use cases.

#### Scenario: Headlamp attempts an unauthorized operation
- **WHEN** Headlamp requests an action outside its assigned RBAC permissions
- **THEN** the Kubernetes API denies the action

### Requirement: Private UI failure does not block recovery
The guidance SHALL retain kubectl, k9s, SSH, systemd, and provider-console
procedures that do not depend on Headlamp.

#### Scenario: Headlamp is unavailable
- **WHEN** the Headlamp pod or private endpoint fails
- **THEN** the operator can inspect and recover the cluster through documented command-line paths
