## MODIFIED Requirements

### Requirement: Documented generic workload deployment procedure is a fallback path
`docs/701-workload-handoff.md` SHALL document the generic procedure for
deploying a workload directly into an already-provisioned project
namespace — the kinds of Kubernetes objects typically involved (Deployment
or StatefulSet, Service, Ingress/IngressRoute requesting TLS through the
platform's Traefik `default` TLSStore, Secrets created out-of-band, optional
PersistentVolumeClaim), where that configuration lives (the consuming
project's own repository, never this one), and the generic commands used to
apply it (`kubectl apply`/`helm install`/`helm upgrade`, scoped to the
project's namespace) — but SHALL explicitly identify this as an operator
troubleshooting/fallback procedure, not the platform's normal deployment
path. The normal deployment path is a reviewed Git change reconciled by the
project's Flux `Kustomization`, documented separately.

#### Scenario: Project maintainer follows the documented fallback procedure
- **WHEN** an operator needs to intervene directly (for example, to debug a
  stuck Flux reconciliation) and follows the documented direct-deployment
  procedure for a project's workload manifests
- **THEN** they can identify which object kinds they need to supply, which
  platform-provided references (namespace, quota, TLS) their manifests
  must point to, and which command applies them — without this repository
  specifying the manifests' actual contents

#### Scenario: Project maintainer looks for the normal deployment path
- **WHEN** a project maintainer new to the platform reads the deployment
  documentation to learn how to ship a routine change
- **THEN** the documentation directs them to the Git-based Flux
  reconciliation path as the normal procedure, and identifies the direct
  `kubectl`/`helm` procedure as a fallback for operator troubleshooting only
