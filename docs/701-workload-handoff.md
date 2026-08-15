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
the Flux GitOps platform — including each project's `GitRepository`,
`Kustomization`, and least-privilege `flux-deployer` RBAC, and the
sanitized deployment-target descriptor generated for it
([Flux GitOps platform](402-flux-gitops.md)) — private administration
([Private cluster administration](501-administration.md)), and automated
platform maintenance ([Automated maintenance](601-maintenance.md)). It
never selects a version for, or deploys, any of the workloads listed
above. When this change is implemented and verified, no portfolio
application or database exists on the cluster — only the platform
foundation does.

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
- [ ] **Explicit versions**: every container image is pinned to an
      immutable digest (`image: <repo>@sha256:<digest>`, not a mutable tag
      such as `:latest` or even an explicit version tag) — see [Flux
      GitOps platform](402-flux-gitops.md) for why: the reviewed Git
      commit that Flux reconciles should record exactly which image
      identity is running. Any Helm chart used is likewise pinned to an
      explicit chart version — no unpinned chart version.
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
      through Traefik, TLS-terminated by the platform-managed Origin
      certificate from [Single-node K3s
      setup](401-k3s-setup.md#origin-tls-for-public-ingress) — never a
      NodePort or a route that bypasses Cloudflare, and never a project's
      own copy of the certificate's private key. Any administrative or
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

This section documents two paths for getting a project's workload running
once its namespace/Flux foundation exists ([Flux GitOps platform
§7–§9](402-flux-gitops.md#7-project-onboarding-input)). Both are guidance
for the operator or project maintainer to follow themselves — **no script
or automation in this repository performs any step of either path**,
consistent with every other remote-action section in this documentation
set.

**What a project typically supplies**, on either path: the common object
kinds are a `Deployment` or `StatefulSet`, a `Service`, an `Ingress`
requesting TLS through the platform's Traefik `default` TLSStore (see
[Single-node K3s setup: Origin TLS for public
ingress](401-k3s-setup.md#origin-tls-for-public-ingress) — no per-namespace
certificate copy, no `tls.secretName` referencing platform material),
`Secret`s created out-of-band and never committed (see [Secrets and
private information](secrets.md)), and, if the workload is stateful, a
`PersistentVolumeClaim`. These are the common shapes, not a requirement —
a workload may need a different combination. This section does not show
example manifest content: what these objects contain is the consuming
project's own design, per [7.1](#71-ownership-boundary). Every image
reference uses an immutable digest, per [7.3](#73-consuming-project-checklist).

**Where this configuration lives**: the consuming project's own
repository, at the `manifestPath` named in its deployment-target
descriptor ([Flux GitOps platform
§10](402-flux-gitops.md#10-deployment-target-descriptor)). This repository
holds no workload manifests, Helm charts, or `values.yaml` for any
specific project, before or after this section.

### Normal path: a reviewed Git change, reconciled by Flux

This is the platform's normal deployment path. A project maintainer merges
a reviewed manifest change into the branch named in their deployment
target's `repository.trackedBranch` — nothing else. Flux's
`source-controller` picks up the new commit on its `GitRepository`'s next
`interval` (or immediately, if an operator runs [Flux GitOps platform
§6](402-flux-gitops.md#6-project-reconciliation-identity)'s manual
reconcile), and `kustomize-controller` applies the change, impersonating
that environment's `flux-deployer` ServiceAccount. The project maintainer
never runs `kubectl` or `helm` against this cluster, never holds a
kubeconfig, ServiceAccount token, or SSH access to it.

**Verifying it deployed**:

```bash
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml get kustomizations -n project-<PROJECT_NAME>
sudo kubectl rollout status deployment/<name> -n project-<PROJECT_NAME>
sudo kubectl get pods -n project-<PROJECT_NAME>
```

Expect the `Kustomization` `Ready` with a `Last reconciled` time matching
the merged commit, rollout completion, and pod readiness — confirming this
satisfies [7.3](#73-consuming-project-checklist)'s "Verification"
checklist item.

### Fallback path: direct kubectl/helm, for operator troubleshooting only

This is **not** the normal path — it is an operator's fallback for
inspecting or intervening directly (for example, debugging a stuck
`Kustomization`), scoped to the project's own namespace, using access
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

A change applied this way is **not** recorded in Git and will be
overwritten or pruned on the project's next Flux reconciliation
(`prune: true` — [Flux GitOps platform
§7](402-flux-gitops.md#7-project-onboarding-input)) unless the operator
also suspends that `Kustomization` first
([501 §5.6](501-administration.md#56-flux-administration)). Use this path
to diagnose a problem, not to ship a routine change.

Container images, Helm charts, database engines, and their versions are
never specified by this section or this repository — they remain the
consuming project's own decisions per [7.1](#71-ownership-boundary). This
section names object kinds and platform-provided references only.

To confirm the normal path and the edge boundary work together end to end
on the platform's real hostname — including the apex specifically — see
[7.7 Platform readiness smoke test](#77-platform-readiness-smoke-test).

## 7.7 Platform readiness smoke test

This is an optional, human-run drill an operator runs to prove the full
edge-to-pod path works on the platform's real hostname before handing the
platform to a real project, or after any platform-layer change that
touches DNS, TLS, or ingress. **No script or automation in this repository
performs any step of it, and it runs on demand** — this platform does not
schedule or continuously monitor it. It applies [7.6](#76-deploying-a-workload-into-a-provisioned-namespace)'s
own procedure to a throwaway, generic fixture and tears it down
immediately after.

**Prerequisite**: the platform layers this drill exercises are already
individually verified — the platform Origin CA Secret ([Origin TLS for
public ingress](401-k3s-setup.md#origin-tls-for-public-ingress)) and
Cloudflare DNS/firewall ([Cloudflare edge
§1](302-cloudflare-edge.md#1-cloudflare-dns-and-origin-ca)). This drill is
also [Origin TLS for public ingress](401-k3s-setup.md#origin-tls-for-public-ingress)'s
own documented way to verify the platform `default` TLSStore before
relying on it for real projects — that's why it uses a plain namespace and
a direct `kubectl` deployment rather than the Flux onboarding procedure
([Flux GitOps platform §7–§9](402-flux-gitops.md#7-project-onboarding-input)):
this drill tests the edge/TLS boundary specifically, not project
tenancy/RBAC, so it doesn't need a `flux-deployer` ServiceAccount, a
`GitRepository`, or a Git repository to reconcile from.

**1. Confirm the apex is covered by the Origin CA certificate.** A
wildcard entry (`*.<PORTFOLIO_DOMAIN>`) does **not** cover the bare apex
(`<PORTFOLIO_DOMAIN>`) — they are separate SAN entries. Check the existing
certificate's SAN list (Cloudflare dashboard: SSL/TLS → Origin Server → the
certificate, or the API). If the apex is missing, follow [Cloudflare edge
§1](302-cloudflare-edge.md#1-cloudflare-dns-and-origin-ca)'s existing
certificate creation/reissue steps to add it — this drill does not define
a separate certificate procedure.

**2. Provision a disposable placeholder namespace** — just the namespace,
no RBAC or quota scaffolding, since this drill runs directly with the
operator's own cluster access rather than through the Flux onboarding
procedure:

```bash
sudo kubectl create namespace project-smoketest
```

**3. Deploy a stock, unmodified static-content workload** — no custom
image, no build step, and no manifest committed to this or any repository,
just a container that answers HTTP, with an `Ingress` that requests TLS
**without** its own `tls.secretName` — this is the specific behavior that
proves the platform `default` TLSStore resolves the certificate on its
own:

```bash
sudo kubectl create deployment smoketest --image=nginx:alpine -n project-smoketest
sudo kubectl expose deployment smoketest --port=80 -n project-smoketest
sudo kubectl create ingress smoketest \
  --class=traefik \
  --rule="<PORTFOLIO_DOMAIN>/*=smoketest:80" \
  -n project-smoketest
```

Substitute `<PORTFOLIO_DOMAIN>` with the platform's real apex hostname —
deliberately the apex, not a subdomain, since that's the coverage gap step
1 checks for.

If step 4's `curl` fails specifically on the TLS handshake (not on
routing), the `default` TLSStore isn't resolving as expected — before
troubleshooting further, apply [Origin TLS for public
ingress](401-k3s-setup.md#origin-tls-for-public-ingress)'s documented
fallback (a namespace-local Secret copy, this namespace's `Ingress`
re-created with `tls=cloudflare-origin-cert` added to the `--rule` above)
and re-run step 4 to confirm the fallback itself works, then record the
TLSStore verification as failed for this Traefik version per that
section.

**4. Verify end to end**, reusing [Cloudflare edge
§3](302-cloudflare-edge.md#3-verifying-the-edge-boundary)'s existing
commands with `<PORTFOLIO_DOMAIN>` substituted (Cloudflare-proxied
resolution, successful HTTPS through Cloudflare, failed direct-origin
access), plus [7.6](#76-deploying-a-workload-into-a-provisioned-namespace)'s
rollout and pod-readiness checks:

```bash
sudo kubectl rollout status deployment/smoketest -n project-smoketest
sudo kubectl get pods -n project-smoketest
curl -sSI https://<PORTFOLIO_DOMAIN>/
```

Expect the rollout to complete, the pod `Running`/`Ready`, and the `curl`
to return a successful response through Cloudflare — confirming the same
edge-boundary checks in 302 §3 hold on the apex specifically, not only on
a subdomain.

**5. Tear down immediately after verification** — this step is required,
not optional cleanup. The fixture is disposable by design and must not
linger as a de facto permanent apex site; the platform's eventual real
portfolio directory is a separate project's own deployment, not this
drill's output:

```bash
sudo kubectl delete namespace project-smoketest
```

Also remove any DNS record added solely for this test. If the apex record
already existed for another reason (for example, it will host the
eventual portfolio directory), leave the DNS record itself in place and
only remove the namespace and workload.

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
