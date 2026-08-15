## MODIFIED Requirements

### Requirement: Workloads receive bounded tenancy foundations
The platform guidance SHALL define namespaces, service accounts, scoped
RBAC, resource requests and limits, and namespace quotas suitable for
multiple portfolio projects on a 4 GB server. Per-project RBAC SHALL follow
least privilege: a namespace's `flux-deployer` ServiceAccount SHALL be
scoped to the workload resource kinds Flux reconciliation actually needs
(`deployments.apps`, `services`, `ingresses.networking.k8s.io` with full
reconciliation verbs; `replicasets.apps`, `pods` read-only), and SHALL NOT
be granted a broad `resources: ["*"]`/`verbs: ["*"]` Role.

#### Scenario: New portfolio workload is admitted
- **WHEN** a project is deployed to its assigned namespace
- **THEN** it uses a project-scoped `flux-deployer` identity, is subject to
  documented resource bounds, and its Role permits only the workload
  resource kinds Flux reconciliation needs

#### Scenario: Operator reviews a project's Role for unnecessary breadth
- **WHEN** an operator inspects a project's `flux-deployer` Role
- **THEN** it does not include a wildcard `resources: ["*"]` or
  `verbs: ["*"]` rule

## ADDED Requirements

### Requirement: Shared Origin TLS is exposed through a platform-owned Traefik default TLSStore
The Cloudflare Origin CA certificate SHALL remain a single platform-owned
Kubernetes Secret, exposed to every project's `Ingress` through Traefik's
`TLSStore` named `default`. A project's `Ingress` SHALL request TLS without
holding, receiving, or managing a copy of the certificate or its private
key. The platform installation SHALL verify that the installed K3s Traefik
version and CRDs support a `default` TLSStore resolving across namespaces
before this becomes the documented default path; where verification fails,
the guidance SHALL document an explicit, clearly labeled fallback that
creates operator-managed, namespace-local TLS Secret copies instead.

#### Scenario: Two projects use HTTPS
- **GIVEN** project A and project B have hostnames covered by the existing
  Cloudflare Origin CA certificate
- **WHEN** both projects expose HTTPS through Traefik
- **THEN** both use the platform-managed Origin certificate through the
  `default` TLSStore
- **AND** neither project's namespace holds a copy of the private key

#### Scenario: Installed Traefik version does not support the default TLSStore
- **WHEN** the platform installation verification finds the installed K3s
  Traefik version or CRDs do not support a cross-namespace `default`
  TLSStore
- **THEN** the documented fallback (operator-created, namespace-local TLS
  Secret copies, never committed to Git, never created by a project's
  `flux-deployer`) is used instead, and this is recorded as a deliberate,
  dated deviation
