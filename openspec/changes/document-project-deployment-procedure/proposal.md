## Why

An operator asked how to actually deploy a project into K3s and found two
gaps: `docs/401-k3s-setup.md` §4.4's `namespace-template.yaml` has no apply
command and no verification step (it's shown as a code block only), and
`docs/701-workload-handoff.md` documents *what* a consuming project must
satisfy (the checklist in §7.3) but never *how* an operator provisions the
namespace foundation or what the generic deployment procedure looks like
once it exists — leaving a real procedural gap between "namespace exists"
and "workload is running." This platform's stated boundary is that it
never *performs* application deployment (`101-architecture.md`'s
non-goals, `701`'s own opening framing) — that boundary is preserved here:
this change adds documentation of the generic procedure, commands, and
config-object shapes an operator/project follows, not a script or action
this repository executes.

## What Changes

- Add the missing apply command and a verification block to
  `docs/401-k3s-setup.md` §4.4, so provisioning a project's namespace
  foundation (`namespace-template.yaml`, per-project, substituting
  `<PROJECT_NAME>`) is a complete, runnable, checkable procedure — not just
  a YAML example.
- Add a new section to `docs/701-workload-handoff.md` (e.g. "7.6 Deploying
  a workload into a provisioned namespace") documenting the generic
  procedure a project follows once its namespace exists: the standard set
  of Kubernetes objects a project typically supplies (Deployment/
  StatefulSet, Service, Ingress/IngressRoute referencing
  `edge/cloudflare-origin-cert`, Secrets created out-of-band, optional
  PVC), where that configuration lives (the project's own repository —
  never this one), the generic apply commands
  (`kubectl apply -f <dir>` or `helm install/upgrade`, scoped to the
  project's namespace and RBAC), and generic post-deploy verification
  (rollout status, pod readiness, the smoke-test expectation already
  required by §7.3's checklist).
- Explicitly reaffirm, in the new section's own text, that this remains
  documentation/guidance for the operator or project maintainer to follow
  themselves — no script or automation in this repository performs any
  step of it, consistent with every other remote-action section in this
  repository.
- Leave every project-specific decision (which container image, which
  chart, PostgreSQL/Kestra/Prometheus/Grafana choices and versions) exactly
  where `701`'s §7.1 already places it: owned by the consuming project, not
  specified here.

## Capabilities

### New Capabilities

- `project-deployment-procedure`: the documented, generic, human-run
  procedure — from an already-provisioned project namespace through to a
  verified running workload — that an operator or project maintainer
  follows to deploy a project's workload onto this platform, including the
  namespace-provisioning step this procedure depends on.

### Modified Capabilities

(none — no existing `openspec/specs/` capability governs project
onboarding/deployment procedure; this is the first)

## Impact

- **Documentation**: `docs/401-k3s-setup.md` §4.4 (apply command +
  verification for the namespace template), `docs/701-workload-handoff.md`
  (new deployment-procedure section, cross-referenced from §7.3's existing
  checklist).
- **No host/cluster state change**: this change adds documentation only;
  it does not deploy, install, or configure anything on the VPS itself.
- **Boundary preserved, not changed**: `101-architecture.md`'s ownership
  table and non-goals (this platform never deploys the Python application,
  its database, or its observability stack) are unchanged — the new
  section documents *procedure*, not a repository-performed action, and
  every project-specific decision stays with the consuming project per
  `701`'s §7.1.
- **Out of scope**: any project-specific manifest, chart, or configuration
  value; automating any part of this procedure with a repository script;
  changing what this platform provisions before a project namespace exists
  (covered by `401-k3s-setup.md` §4.4 as already designed).
