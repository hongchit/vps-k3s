## ADDED Requirements

### Requirement: K3s is installed as one non-HA server
The guidance SHALL install one K3s server using embedded SQLite, default K3s
networking, bundled Traefik, and an explicit configuration file. It SHALL NOT
configure an external K3s datastore or additional server or agent nodes.

#### Scenario: Fresh K3s installation
- **WHEN** a human operator completes the documented installation
- **THEN** exactly one node becomes Ready and the K3s datastore is embedded SQLite

### Requirement: Kubernetes control-plane access is private
The Kubernetes API SHALL be reachable by authorized administrators over
Tailscale and SHALL NOT be permitted through the public firewall.

#### Scenario: Public API connection
- **WHEN** an unaffiliated Internet client attempts to connect to TCP 6443
- **THEN** the connection is rejected before reaching the Kubernetes API

### Requirement: Kubernetes Secrets are encrypted at rest
The K3s configuration SHALL enable Secret encryption at initial installation,
and the guidance SHALL include status verification and warnings for encryption
key rotation.

#### Scenario: Encryption configuration is verified
- **WHEN** K3s installation verification runs
- **THEN** K3s reports Secret encryption enabled with a completed encryption state

### Requirement: Workloads receive bounded tenancy foundations
The platform guidance SHALL define namespaces, service accounts, scoped RBAC,
resource requests and limits, and namespace quotas suitable for multiple
portfolio projects on a 4 GB server.

#### Scenario: New portfolio workload is admitted
- **WHEN** a project is deployed to its assigned namespace
- **THEN** it uses a project-scoped identity and is subject to documented resource bounds

### Requirement: K3s state remains excluded from Git
Kubeconfigs, K3s server tokens, datastore files, encryption configuration
material, and live cluster identifiers SHALL remain outside tracked files.

#### Scenario: Local repository validation runs
- **WHEN** tracked and untracked project files are scanned before commit
- **THEN** no live K3s credential, kubeconfig, token, or datastore content is accepted
