## Why

`docs/701-workload-handoff.md §7.6` currently hands a consuming project the
platform's own `kubectl apply -f`/`helm install`/`helm upgrade` procedure —
a project must reach the Kubernetes API directly to deploy, and its
`Ingress` must hold its own copy of the Cloudflare Origin CA private key
(`docs/401-k3s-setup.md`'s "Origin TLS for public ingress" section, copied
again in `701 §7.6`). That couples every consuming project to this VPS's
implementation and to private key material it should never need. As a
second portfolio project is onboarded, this platform should instead give
each project a Git-based deployment contract — declare desired state in its
own repository, and let a shared, platform-owned Flux installation
reconcile it — without the project ever needing a kubeconfig, a K3s token,
or a copy of the Origin CA key.

## What Changes

- Install Flux as shared, once-per-cluster K3s infrastructure (pinned
  version, dedicated `flux-system` namespace, documented health/upgrade/
  removal/recovery), distinct from anything a project onboarding adds.
- Define the Flux multi-tenancy model: project reconciliation runs under a
  namespace-scoped, least-privilege `flux-deployer` ServiceAccount via
  `Kustomization.spec.serviceAccountName` — never controller-level or
  cluster-admin privileges.
- Replace the existing broad tenancy `Role` (`resources: ["*"]`,
  `verbs: ["*"]`, `docs/401-k3s-setup.md §4.4`) with a least-privilege
  `flux-deployer` Role per project deployment namespace, scoped to the
  workload resources Flux actually reconciles, and explicitly denying
  Secret reads, RBAC mutation, and cross-namespace access.
- Add a project onboarding procedure that renders (locally, no cluster
  access) per-environment `Namespace`/`ServiceAccount`/`Role`/
  `RoleBinding`/`LimitRange`/`ResourceQuota`/`GitRepository`/`Kustomization`
  resources from non-secret project metadata, for operator review before
  any `kubectl apply`.
- Add a sanitized, machine-readable deployment-target descriptor generated
  from that same onboarding configuration — safe to hand to a project
  repository — that names namespaces, Flux object names, and TLS/ingress
  expectations, and contains no VPS/Tailscale address, kubeconfig, token,
  or certificate material.
- **BREAKING**: replace the per-namespace copy of the Cloudflare Origin CA
  Secret (`docs/401-k3s-setup.md`'s "Origin TLS for public ingress";
  `docs/701-workload-handoff.md §7.6`'s "Copying the Origin CA Secret into
  the project's namespace") with a single platform-owned certificate
  exposed through Traefik's `default` `TLSStore`. A project's `Ingress`
  requests TLS but never holds, receives, or manages the certificate or its
  private key.
- **BREAKING**: the direct `kubectl apply -f`/`helm install`/`helm upgrade`
  procedure in `docs/701-workload-handoff.md §7.6` and
  `docs/401-k3s-setup.md §4.4` stops being the normal deployment path; it
  becomes an operator troubleshooting/fallback procedure. Normal deployment
  is a reviewed Git change to the project's tracked branch, reconciled by
  Flux.
- Classify Secrets into platform-owned, project-bootstrap (namespace-local,
  operator-created, never in Git), and application-runtime categories, and
  document an acceptance gate (Flux health, RBAC boundary checks, quota,
  TLS, registry-secret presence) run before a deployment target is handed
  to a project.

## Capabilities

### New Capabilities

- `flux-gitops-platform`: Flux installed once as shared K3s infrastructure
  — pinned version, dedicated `flux-system` namespace, health/upgrade/
  removal/recovery procedures, and the namespace-scoped ServiceAccount
  impersonation model every project Kustomization reconciles under.
- `project-gitops-onboarding`: the repeatable per-project onboarding
  procedure — locally rendered namespace/RBAC/quota/`GitRepository`/
  `Kustomization` resources, a least-privilege `flux-deployer`
  ServiceAccount per environment namespace, the sanitized deployment-target
  descriptor, the three-way Secret ownership classification, and the
  acceptance gate run before a deployment target is handed to a project.

### Modified Capabilities

- `single-node-k3s`: the per-namespace copied Origin CA Secret is replaced
  by a platform-owned Traefik default `TLSStore`, and the broad
  `project-<name>-editor` tenancy `Role` example is replaced by the
  least-privilege Flux tenancy model.
- `portfolio-workload-handoff`: the platform-supplies list gains Flux
  resources (`GitRepository`, `Kustomization`, `flux-deployer` RBAC,
  platform TLS termination) and the project no longer needs direct
  Kubernetes API access — deployment is a reviewed Git change, not a
  project-run `kubectl`/`helm` command.
- `project-deployment-procedure`: the documented `kubectl apply`/
  `helm install`/`helm upgrade` procedure becomes an operator
  troubleshooting/fallback path; the normal path is Flux reconciling the
  project's Git repository via the onboarded `GitRepository`/
  `Kustomization`.

## Impact

- **Documentation**: `docs/401-k3s-setup.md` (Origin TLS section, §4.4
  tenancy foundations), `docs/501-administration.md` (Flux CLI/operator
  administration alongside Helm/kubectl/k9s/Headlamp), and
  `docs/701-workload-handoff.md` (§7.1 platform-supplies list, §7.6
  deployment procedure). A new `docs/402-flux-gitops.md` is likely needed
  for Flux installation, tenancy, onboarding, and TLS platform integration,
  to keep `401` from growing unmanageably large — a `design.md` decision.
  `docs/101-architecture.md`'s non-goals list currently excludes "GitOps"
  and its ownership table doesn't mention Flux; both need a documentation
  update for consistency (no new capability spec — that table mirrors
  requirements owned by the capabilities above).
- **No host/cluster state change from this proposal itself**: this change
  is documentation and, where local-only (no `kubectl`/`helm`/`ssh`
  invocation, per `scripts/validate.sh`'s prohibited-remote-command check),
  a local rendering script — never a script that reaches the cluster or
  provisions infrastructure, consistent with `AGENTS.md`'s execution
  boundary.
- **Secret handling**: no Cloudflare Origin CA private key, kubeconfig,
  K3s token, or ServiceAccount token is ever written to a project
  repository or the generated deployment-target descriptor.
- **Out of scope**: Flux image automation/promotion, SOPS, External Secrets
  Operator, cert-manager, Vault, Argo CD, automatic Cloudflare DNS
  management, multi-cluster GitOps, and hardened (non-trusted-tenant)
  multi-tenancy — this remains organizational containment among trusted,
  self-owned portfolio projects, consistent with `docs/401-k3s-setup.md
  §4.4`'s existing framing.
