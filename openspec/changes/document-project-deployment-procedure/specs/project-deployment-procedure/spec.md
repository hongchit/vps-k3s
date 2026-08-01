## ADDED Requirements

### Requirement: Namespace provisioning is a complete, runnable procedure
`docs/401-k3s-setup.md` §4.4 SHALL include, alongside the
`namespace-template.yaml` example, the command to apply it and a
verification step confirming the resulting namespace, ServiceAccount,
Role, RoleBinding, LimitRange, and ResourceQuota all exist as expected.

#### Scenario: Operator provisions a new project namespace
- **WHEN** an operator copies `namespace-template.yaml`, substitutes
  `<PROJECT_NAME>` consistently, and follows the documented apply command
- **THEN** `sudo k3s kubectl get namespace project-<PROJECT_NAME>` reports
  `Active`, and `sudo k3s kubectl get sa,role,rolebinding,limitrange,
  resourcequota -n project-<PROJECT_NAME>` shows all six objects present

#### Scenario: RBAC boundary is confirmed both ways
- **WHEN** an operator runs the documented `auth can-i` checks for the
  project's deployer ServiceAccount
- **THEN** the ServiceAccount can act within its own namespace but cannot
  act in `admin` or another project's namespace

### Requirement: Documented generic workload deployment procedure
`docs/701-workload-handoff.md` SHALL document the generic procedure for
deploying a workload into an already-provisioned project namespace: the
kinds of Kubernetes objects typically involved (Deployment or StatefulSet,
Service, Ingress/IngressRoute referencing `edge/cloudflare-origin-cert`,
Secrets created out-of-band, optional PersistentVolumeClaim), where that
configuration lives (the consuming project's own repository, never this
one), and the generic commands used to apply it
(`kubectl apply`/`helm install`/`helm upgrade`, scoped to the project's
namespace).

#### Scenario: Project maintainer follows the documented procedure
- **WHEN** a project maintainer, with an already-provisioned namespace,
  follows the documented deployment procedure for their own workload
  manifests
- **THEN** they can identify which object kinds they need to supply, which
  platform-provided references (namespace, quota, TLS secret) their
  manifests must point to, and which command applies them — without this
  repository specifying the manifests' actual contents

### Requirement: Documented generic post-deploy verification
The new deployment-procedure section SHALL document generic verification
steps (rollout/readiness status, a basic reachability or smoke-test
expectation) that satisfy the "Verification" item already required by
§7.3's consuming-project checklist.

#### Scenario: Project maintainer verifies their deployment
- **WHEN** a project maintainer follows the documented verification steps
  after applying their workload manifests
- **THEN** they can confirm rollout completion (e.g. `kubectl rollout
  status`) and pod readiness in their own namespace, satisfying §7.3's
  "Verification" checklist item

### Requirement: Procedure documents guidance, not repository-performed action
The new deployment-procedure section SHALL explicitly state that it
documents a human-run procedure for the operator or project maintainer to
follow, and that no script or automation in this repository performs any
step of it — consistent with this repository's stated execution boundary.

#### Scenario: Reader confirms no repository automation is implied
- **WHEN** a reader reviews the new section for whether any repository
  script or CI process performs the deployment
- **THEN** the text explicitly states the procedure is human-run and lists
  no repository script or automated pipeline that executes it

### Requirement: Project-specific decisions remain out of scope
The new deployment-procedure section SHALL NOT specify or recommend
project-specific choices (container images, Helm charts, database engines,
or their versions) — those remain the consuming project's own decisions
per §7.1's ownership boundary.

#### Scenario: Section contains no project-specific prescriptions
- **WHEN** a reader checks the new section for any reference to a specific
  database engine, chart, or image beyond the platform's own
  (`edge/cloudflare-origin-cert`, namespace/RBAC scaffolding)
- **THEN** no such project-specific prescription is present; only generic
  object kinds and platform-provided references are described
