## ADDED Requirements

### Requirement: Each project environment gets an independent GitRepository and Kustomization
The onboarding procedure SHALL create a Flux `GitRepository` and a separate
`Kustomization` per project environment (for example, `poc` and
`persistent`), each referencing an independent repository path. A public
repository's `GitRepository` SHALL NOT require a Git credential. Each
`Kustomization` SHALL set `prune: true`, `wait: true`, a bounded `timeout`,
a reviewed `interval`, and `serviceAccountName` set to the environment's
`flux-deployer` ServiceAccount.

#### Scenario: Two environments for one project
- **WHEN** a project defines `poc` and `persistent` environments pointing at
  different repository paths
- **THEN** the onboarding procedure renders two independent `Kustomization`
  resources, and neither environment's reconciliation mutates the other
  environment's manifests

#### Scenario: Manifest is removed from Git
- **GIVEN** Flux previously created a resource from a project's tracked path
- **WHEN** the resource is removed from that path in Git
- **THEN** the project's `Kustomization` (`prune: true`) removes the
  obsolete Kubernetes object on the next reconciliation

#### Scenario: Rollout cannot become healthy
- **WHEN** a reconciled Deployment cannot become ready before the
  `Kustomization`'s configured `timeout`
- **THEN** the `Kustomization` reports `NotReady` through its Flux/Kubernetes
  status rather than waiting indefinitely

### Requirement: Each project deployment namespace has a least-privilege flux-deployer identity
Each project deployment namespace SHALL contain a ServiceAccount named
`flux-deployer` bound to a Role that permits only the verbs Flux
reconciliation needs on `deployments.apps`, `services`, and
`ingresses.networking.k8s.io` (`get`, `list`, `watch`, `create`, `update`,
`patch`, `delete`), and read-only verbs (`get`, `list`, `watch`) on
`replicasets.apps` and `pods`. The Role SHALL NOT grant permission to read
Secrets, create or modify Roles/RoleBindings, access Nodes, modify
Namespaces, access another project's namespace, create ClusterRoles or
ClusterRoleBindings, or modify Flux controllers or Traefik platform
configuration.

#### Scenario: Flux reconciles a Deployment
- **GIVEN** `flux-deployer` is bound to the project's least-privilege Role
- **WHEN** Flux applies a reviewed Deployment, Service, and Ingress from the
  project's tracked Git path
- **THEN** reconciliation succeeds

#### Scenario: Flux attempts to read a Secret
- **GIVEN** the same `flux-deployer` ServiceAccount
- **WHEN** `kubectl auth can-i get secrets --as=system:serviceaccount:<project-namespace>:flux-deployer -n <project-namespace>` is run
- **THEN** the result is `no`

#### Scenario: Cross-project access is attempted
- **WHEN** `flux-deployer` from one project's namespace is checked for
  access to patch a Deployment in another project's namespace
- **THEN** `kubectl auth can-i` reports `no`

### Requirement: Onboarding renders reviewable resources locally before anything is applied
The onboarding procedure SHALL accept only non-secret project metadata
(project name, repository URL, tracked branch, environment names,
namespaces, manifest paths, public hostnames, a quota profile) as input,
and SHALL render the resulting namespace, ServiceAccount, Role,
RoleBinding, LimitRange, ResourceQuota, GitRepository, and Kustomization
resources to local files for operator review before any resource is
applied to the cluster. The rendering step SHALL NOT invoke `kubectl`,
`flux`, `helm`, or any other command that reaches the cluster or a remote
system.

#### Scenario: Operator renders a new project's onboarding resources
- **WHEN** an operator runs the documented render procedure against a
  project-onboarding configuration file
- **THEN** a local directory of per-environment Kubernetes YAML files is
  produced, and the operator can inspect every file before running any
  apply command

#### Scenario: Onboarding input contains an infrastructure credential
- **WHEN** an operator reviews the project-onboarding input schema
- **THEN** it has no field for a VPS address, Tailscale address, Kubernetes
  API endpoint, kubeconfig, K3s token, or Flux controller credential

### Requirement: Onboarding emits a sanitized deployment-target descriptor
The onboarding procedure SHALL generate a machine-readable descriptor,
derived from the same onboarding configuration used to render platform
resources, that a project repository can safely hold. The descriptor SHALL
name each environment's namespace, manifest path, and Flux Kustomization,
and SHALL state the ingress controller, TLS mode, and image-digest
expectations. The descriptor SHALL NOT contain a VPS public IP, Tailscale
address, Kubernetes API server URL, kubeconfig, K3s token, Cloudflare
private key, GitHub or GHCR token, ServiceAccount token, or any
node-specific path. Where a project uses a private-registry pull Secret,
the descriptor MAY name the Secret but SHALL NOT expose its contents.

#### Scenario: Descriptor is generated for a project
- **WHEN** the onboarding render procedure completes for a project
- **THEN** a deployment-target descriptor file exists naming that project's
  namespaces, manifest paths, and Flux Kustomization names

#### Scenario: Descriptor is reviewed before handoff
- **WHEN** an operator inspects the generated descriptor before sharing it
  with a project maintainer
- **THEN** it contains no Secret data and none of the excluded
  infrastructure identifiers

### Requirement: Secrets are classified by ownership before onboarding is handed off
The guidance SHALL classify Secrets into three categories: platform secrets
(owned exclusively by the platform, for example the Cloudflare Origin CA
private key), project bootstrap secrets (created by the operator in the
project's namespace out-of-band, for example a registry pull credential,
and never committed to Git), and application runtime secrets (owned by the
project, provisioned through a documented out-of-band mechanism, and only
referenced — never required in plaintext — by Flux reconciliation).

#### Scenario: Project needs a private-registry pull credential
- **WHEN** a project's onboarding requires pulling a private GHCR image
- **THEN** the operator creates the pull Secret directly in the project's
  namespace out-of-band, and it is never committed to the project's
  repository

#### Scenario: Application declares a runtime secret reference
- **WHEN** a project's manifest references a Kubernetes Secret for a
  database password or API credential
- **THEN** Flux reconciles the reference without requiring the Secret's
  plaintext value to exist anywhere in Git

### Requirement: Deployment target readiness is verified before handoff
Before a deployment-target descriptor is handed to a project, the
documented acceptance gate SHALL verify Flux controller and project
`GitRepository`/`Kustomization` readiness, the project's RBAC boundary
(both permitted and denied checks from the least-privilege `flux-deployer`
requirement), presence of the namespace's ResourceQuota and LimitRange,
resolution of the platform TLS certificate, and — for private images —
presence and type of the registry pull Secret without printing its
contents. The verification report SHALL contain no Secret values.

#### Scenario: Onboarding passes acceptance
- **WHEN** an operator runs the documented acceptance checks for a newly
  onboarded project
- **THEN** every check (Flux readiness, RBAC boundary, quota, TLS, registry
  secret where applicable) passes before the deployment-target descriptor
  is shared with the project

#### Scenario: RBAC boundary check fails
- **WHEN** the documented `kubectl auth can-i` checks show `flux-deployer`
  can read Secrets or modify RoleBindings
- **THEN** the acceptance gate is treated as failed and the descriptor is
  not handed to the project until the RBAC is corrected
