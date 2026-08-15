## MODIFIED Requirements

### Requirement: Platform and portfolio responsibilities are separated
This project SHALL define the reusable host, K3s, and Flux GitOps platform
but SHALL leave Python application, PostgreSQL/pgvector, Kestra,
Prometheus, and Grafana deployment details to the Python portfolio
project. The platform-supplies list SHALL include a ready project
namespace, quota/limits, a Flux `GitRepository` and `Kustomization` per
environment, least-privilege `flux-deployer` RBAC, Traefik ingress
capability, shared Origin TLS termination, an optional registry pull
Secret, and a sanitized deployment-target descriptor. The
project-supplies list SHALL include application manifests, an immutable
image digest, Services, Ingress hostname/routing intent, probes, resource
requests/limits, project-specific runtime Secret references, and health
expectations.

#### Scenario: Platform foundation is completed
- **WHEN** this change is implemented and verified
- **THEN** no portfolio application or database is deployed by this project

#### Scenario: Project checks what the platform supplies
- **WHEN** a project maintainer reviews their deployment-target descriptor
- **THEN** it identifies exactly which namespace, Flux objects, and TLS
  posture the platform already provides, and which items (manifests,
  image digest, runtime Secrets) remain the project's own responsibility

### Requirement: Workload handoff defines minimum safeguards
The platform SHALL document that each consuming project must supply
explicit image versions (as immutable digests, `image: <repo>@sha256:<digest>`,
not a mutable tag), Kubernetes resource bounds, secrets outside Git,
ingress classification, authentication controls, and verification steps.

#### Scenario: Public Python service is handed off
- **WHEN** the Python project adds its public service
- **THEN** its deployment declares Google Login protection, bounded usage,
  resource limits, an immutable image digest, and Cloudflare-routed
  ingress through the platform's Traefik `default` TLSStore

#### Scenario: Project manifest uses a mutable image tag
- **WHEN** a project's reviewed manifest specifies `image: <repo>:latest`
  or another mutable tag instead of a digest
- **THEN** the handoff contract identifies this as not satisfying the
  "Explicit versions" safeguard

## ADDED Requirements

### Requirement: Normal deployment is a reviewed Git change, not direct cluster access
A project's normal deployment path SHALL be a reviewed change to its
tracked Git branch, reconciled by the project's Flux `Kustomization`. A
normal project CI/CD workflow SHALL NOT require a kubeconfig, a Kubernetes
ServiceAccount credential, SSH access to the VPS, Tailscale access, or a
Flux controller credential. Direct `kubectl apply`/`helm install`/
`helm upgrade` against the cluster, run by the project itself, SHALL NOT be
the documented normal deployment path.

#### Scenario: Project deploys a change
- **WHEN** a project maintainer merges a reviewed manifest change into the
  tracked branch named in their deployment-target descriptor
- **THEN** Flux reconciles the change onto the cluster without the project
  maintainer running any `kubectl` or `helm` command themselves

#### Scenario: Project CI workflow is reviewed for cluster credentials
- **WHEN** an operator or project maintainer reviews the project's CI
  configuration
- **THEN** it contains no kubeconfig, Kubernetes ServiceAccount token, SSH
  key, or Flux controller credential
