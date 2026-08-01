# Portfolio Workload Handoff

Reviewed: 2026-07-30

This document is the contract between this platform and the independently
owned Python portfolio project. It defines what the platform provides and
what every consuming project must supply — it does not deploy any
application, database, or observability workload itself. See [Architecture
and responsibilities](101-architecture.md) for how this fits the platform's
layer boundaries.

## 7.1 Ownership boundary

The Python portfolio project owns, versions, and deploys:

- The Python application(s) themselves.
- PostgreSQL/pgvector (including its Kubernetes deployment shape, storage,
  and backup posture, if any).
- Kestra.
- Prometheus and Grafana.

This repository owns the host, K3s installation, namespace/RBAC/quota
foundations ([Single-node K3s setup](401-k3s-setup.md#44-bounded-multi-project-tenancy-foundations)),
private administration ([Private cluster
administration](501-administration.md)), and automated platform maintenance
([Automated maintenance](601-maintenance.md)). It never selects a version for,
or deploys, any of the workloads listed above. When this change is
implemented and verified, no portfolio application or database exists on
the cluster — only the platform foundation does.

## 7.2 Everything runs under K3s

Every portfolio container — including PostgreSQL — is deployed as a
Kubernetes resource (raw manifests or a reviewed Helm release) into its
project's namespace, managed by K3s/containerd. This platform does not
install, and a consuming project must not add, a parallel Docker Compose
stack or host-level systemd service running an application container.
Running two competing supervisors and network models on a 4 GB host is the
specific risk this rule avoids — see the design decision in the change's
`design.md`.

## 7.3 Consuming-project checklist

Before a project namespace goes live, it must satisfy every item below.
This platform's namespace/RBAC scaffolding
([Single-node K3s setup](401-k3s-setup.md#44-bounded-multi-project-tenancy-foundations))
provides the mechanism; the owning project provides the values.

- [ ] **Namespace ownership**: deploys only into its own `project-<name>`
      namespace (or `admin`/`edge` only for platform-level components
      defined by this repository).
- [ ] **Explicit versions**: every container image and Helm chart is
      pinned to an explicit tag/version — no `latest`, no unpinned chart
      version.
- [ ] **Resource bounds**: every container declares CPU/memory `requests`
      and `limits` that fit within the namespace's `LimitRange` and
      `ResourceQuota` ([Single-node K3s
      setup](401-k3s-setup.md#44-bounded-multi-project-tenancy-foundations)),
      or the quota is deliberately raised and justified against
      [7.5](#75-resize-checkpoints).
- [ ] **Secret handling**: all credentials (database passwords, API keys,
      OAuth client secrets) are Kubernetes Secrets created outside Git,
      never committed manifests or Helm `values.yaml` files with inline
      secret values — consistent with [Secrets and private
      information](secrets.md).
- [ ] **Ingress classification**: any public HTTP(S) route is declared
      through Traefik using the Cloudflare Origin CA Secret from [Single-node
      K3s setup](401-k3s-setup.md#origin-tls-for-public-ingress) — never a
      NodePort or a route that bypasses Cloudflare. Any administrative or
      debug UI follows the private-only pattern in [Private cluster
      administration](501-administration.md) instead of public ingress.
- [ ] **Authentication**: any publicly reachable endpoint enforces
      authentication appropriate to its exposure — see
      [7.4](#74-google-login-and-usage-bounds) for the public Python
      service specifically.
- [ ] **Usage limits**: any endpoint capable of generating cost (LLM API
      calls, egress-heavy operations, compute-intensive jobs) enforces a
      bounded rate or quota.
- [ ] **Verification**: the project documents how it confirms its own
      deployment is healthy (readiness checks, a smoke test, or equivalent)
      after applying its manifests.

## 7.4 Google Login and usage bounds

The future public Python service is required, by this handoff contract, to
implement:

- **Google Login** (OAuth 2.0) as its authentication mechanism for any
  publicly reachable interactive endpoint — not implemented by this
  platform, which supplies no application-layer authentication.
- **Bounded cost-generating usage**: rate limits, quotas, or equivalent
  guardrails on any endpoint that consumes metered resources (LLM API
  calls, external API usage, compute-heavy background jobs), so a public,
  unauthenticated-adjacent surface cannot generate unbounded cost.

This platform does not implement Google Login or usage limiting — it only
records them as a requirement the Python project's deployment must satisfy
before its service is exposed through the Cloudflare-routed ingress this
platform provides.

## 7.5 Resize checkpoints

The initial Linode plan is 4 GB. Treat any of the following, observed
consistently rather than as a single spike, as a signal to resize (Linode
Cloud Manager resize, a brief-downtime, human-triggered operation — see
[Linode
foundation](201-linode-foundation.md#1-linode-prerequisites)):

- **Memory**: node memory utilization (`kubectl top node`, or Prometheus
  once the Python project deploys it) sustained above roughly 80% outside
  of a transient upgrade window.
- **Disk**: root or `local-path` storage utilization above roughly 80%, or
  Kestra/Prometheus retention settings that cannot fit their configured
  retention window within available disk.
- **Metrics retention**: the portfolio project's Prometheus retention
  period must be reduced, or storage added, before it silently starts
  dropping older data — treat a forced retention reduction as a resize
  signal rather than a silent acceptance.
- **Concurrency**: request queuing, OOMKills (`kubectl get events
  --field-selector reason=OOMKilling`), or CPU throttling
  (`container_cpu_cfs_throttled_seconds_total` once metrics exist) observed
  repeatedly under normal (non-maintenance) load.

Record the specific resize trigger and new plan size in the operator's own
notes outside Git; this repository does not track live capacity metrics.

## 7.6 Deploying a workload into a provisioned namespace

This section documents the generic, human-run procedure for deploying a
project's workload once its namespace foundation exists — it is guidance
for the operator or project maintainer to follow themselves. **No script
or automation in this repository performs any step of it**, consistent
with every other remote-action section in this documentation set.

**Prerequisite**: the project's namespace/RBAC/quota foundation from
[Single-node K3s setup
§4.4](401-k3s-setup.md#44-bounded-multi-project-tenancy-foundations) is
applied and verified. For any workload that needs a public HTTPS route,
the Cloudflare Origin CA Secret from [Single-node K3s setup: Origin TLS for
public ingress](401-k3s-setup.md#origin-tls-for-public-ingress) also
exists.

**What a project typically supplies**: the common object kinds are a
`Deployment` or `StatefulSet`, a `Service`, an `Ingress`/`IngressRoute`
(referencing the `edge/cloudflare-origin-cert` Secret for TLS on any public
route), `Secret`s created out-of-band and never committed (see [Secrets and
private information](secrets.md)), and, if the workload is stateful, a
`PersistentVolumeClaim`. These are the common shapes, not a requirement —
a workload may need a different combination (e.g. a `StatefulSet` instead
of a `Deployment`, or multiple `Service`s). This section does not show
example manifest content: what these objects contain is the consuming
project's own design, per [7.1](#71-ownership-boundary).

**Where this configuration lives**: the consuming project's own
repository. This repository holds no workload manifests, Helm charts, or
`values.yaml` for any specific project, before or after this section.

**Applying it**, scoped to the project's own namespace, using access
already established in [Private cluster
administration](501-administration.md) (`kubectl`/k9s per
[5.4](501-administration.md#54-kubectl-and-k9s), or Headlamp):

```bash
kubectl apply -f <project-manifest-dir>/ -n project-<PROJECT_NAME>
```

or, for a Helm-based project:

```bash
helm install <release-name> <chart> --namespace project-<PROJECT_NAME>
helm upgrade <release-name> <chart> --namespace project-<PROJECT_NAME>
```

**Verifying it deployed**:

```bash
kubectl rollout status deployment/<name> -n project-<PROJECT_NAME>
kubectl get pods -n project-<PROJECT_NAME>
```

Confirming rollout completion and pod readiness here is what satisfies
[7.3](#73-consuming-project-checklist)'s "Verification" checklist item.

Container images, Helm charts, database engines, and their versions are
never specified by this section or this repository — they remain the
consuming project's own decisions per [7.1](#71-ownership-boundary). This
section names object kinds and platform-provided references only.

## Initial platform assumes disposable workload state

This platform provides no high availability, no formal recovery objective,
no external object storage, and no off-site backup in this phase — see
[Single-node K3s setup](401-k3s-setup.md#46-service-inspection-recreation-and-limitations)
for the underlying single-node, unbacked-SQLite limitation. If the VPS is
rebuilt, this repository's documentation
([Linode foundation](201-linode-foundation.md) through
[Automated maintenance](601-maintenance.md)) is sufficient to reconstruct the
**platform** — the host, K3s, administration, and maintenance layers.
Reconstructing the platform does not recover **workload** data (application
databases, Kestra execution history, Prometheus metrics, or anything else
state-bearing); that recovery posture, if ever required, is a decision and
implementation owned by the Python portfolio project, not this platform.
