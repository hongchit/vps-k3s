## ADDED Requirements

### Requirement: Flux is installed once as shared platform infrastructure
The guidance SHALL define Flux as a K3s platform component installed once
per cluster, in a dedicated `flux-system` namespace, using an explicit
pinned version. The guidance SHALL NOT instruct a consuming project to
install its own Flux controller stack.

#### Scenario: Second project is onboarded
- **WHEN** a second portfolio project is provisioned onto an already-healthy
  Flux installation
- **THEN** the documented onboarding procedure creates only project-specific
  namespace and Flux resources
- **AND** does not install another Flux controller stack

#### Scenario: Flux installation uses an unpinned version
- **WHEN** an operator reviews the documented Flux installation command
- **THEN** it specifies an explicit Flux release rather than an unpinned
  "latest" install

### Requirement: Flux installation is verified, upgradable, and recoverable
The guidance SHALL provide commands to verify Flux CRD and controller
readiness after installation, and SHALL document upgrade, rollback, and
removal/recovery procedures.

#### Scenario: Fresh Flux installation
- **WHEN** an operator completes the documented Flux installation
- **THEN** `flux check`, `kubectl get pods -n flux-system`, and
  `kubectl get crd | grep toolkit.fluxcd.io` all report the controllers and
  CRDs as ready

#### Scenario: Cluster is rebuilt
- **WHEN** a replacement VPS with K3s already installed follows this
  platform's documentation
- **THEN** Flux is reconstructable before any project deployment is
  restored, using the same documented installation and verification steps

### Requirement: Project reconciliation never uses controller-level privilege
Flux application reconciliation SHALL use Kubernetes ServiceAccount
impersonation (`Kustomization.spec.serviceAccountName`) bound to
namespace-scoped RBAC. A project's Flux `Kustomization` SHALL NOT reconcile
using the Flux controllers' own unrestricted privileges or cluster-admin.

#### Scenario: Project Kustomization is defined without a serviceAccountName
- **WHEN** an operator reviews a project's Flux `Kustomization` manifest
  before applying it
- **THEN** the documented template requires `spec.serviceAccountName` to be
  set to the project's own `flux-deployer` ServiceAccount, not omitted

#### Scenario: Flux controller RBAC is reviewed
- **WHEN** an operator inspects the RBAC bound to the Flux controllers'
  own ServiceAccounts (as opposed to an impersonated project
  ServiceAccount)
- **THEN** the documentation identifies this scope as platform-owned and
  distinct from any project's `flux-deployer` permissions
