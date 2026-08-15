## Context

`docs/401-k3s-setup.md §4.4` currently provisions a per-project namespace
with a broad `Role` (`resources: ["*"]`, `verbs: ["*"]`) bound to a
`project-<name>-deployer` ServiceAccount, and the project itself is
expected to hold a kubeconfig (or use Headlamp) and run `kubectl apply -f`
or `helm install`/`upgrade` directly against the cluster
(`docs/701-workload-handoff.md §7.6`). TLS for a project's public `Ingress`
requires copying the Cloudflare Origin CA certificate **and private key**
into the project's own namespace as a second Secret, because a Kubernetes
`Ingress`'s `tls.secretName` only resolves within its own namespace
(`docs/401-k3s-setup.md`'s "Origin TLS for public ingress";
`docs/701-workload-handoff.md §7.6`'s "Copying the Origin CA Secret into
the project's namespace"). Both of these are named, in the current
documentation, as deliberate but known-uncomfortable trade-offs — the
second-project scenario is exactly when they become a real cost: another
private-key copy, another broad Role, another project that has to learn
this cluster's mechanics instead of just pushing to Git.

This repository has firm constraints that shape what "GitOps" can mean
here (see `AGENTS.md`, `docs/101-architecture.md`'s execution boundary, and
`scripts/validate.sh`'s `PROHIBITED_REMOTE_PATTERN` check):

- No tracked script may invoke `kubectl`, `helm`, `ssh`, `tailscale`, or
  `linode-cli` — confirmed by a `grep`-based CI gate in `validate.sh`, not
  just a convention. A "generator" script is achievable within this
  constraint (it only writes local files); an "apply" or "status" script
  that talks to the cluster is not — those stay documented operator
  commands, exactly like every other remote action in this doc set.
- Every remote action is a human operator's own deliberate step, run
  outside the Dev Container. Flux itself is the one exception the platform
  deliberately introduces: an in-cluster controller that continuously
  reconciles Git state without an operator re-running a command each time
  — which is the entire point of this change, but it means Flux's own
  installation and health become an administration responsibility
  (`docs/501-administration.md`) in a way no prior platform component was.
- `docs/101-architecture.md`'s non-goals list currently states "GitOps" is
  explicitly excluded. This design reverses that specific exclusion; the
  rest of the non-goals list (multi-node/HA, custom CNI, external secret
  management, database operators, off-site backup automation) is
  unaffected and stays excluded.

## Goals / Non-Goals

**Goals:**

- Flux installed once, as platform infrastructure, with a pinned version
  and documented health/upgrade/removal/recovery — reconstructable the
  same way the rest of the platform already is
  (`docs/401-k3s-setup.md §4.6`'s pattern).
- A project's Flux reconciliation runs under a namespace-scoped,
  least-privilege ServiceAccount — never the Flux controllers' own
  privileges, never cluster-admin.
- A project onboarding procedure that takes only non-secret project
  metadata (name, repo URL, branch, namespaces, hostnames) and renders
  reviewable Kubernetes YAML locally, so an operator applies exactly what
  they inspected — no onboarding step that also applies it non-interactively.
- A sanitized deployment-target descriptor a project repository can safely
  hold, containing Flux/namespace names and TLS/ingress expectations, never
  infrastructure addresses, kubeconfig, tokens, or certificate material.
- One platform-owned Cloudflare Origin CA certificate, reused by every
  project through Traefik's `default` TLSStore, so the private key exists
  in exactly one namespace regardless of project count.
- Keep the existing direct `kubectl`/`helm` procedure available as a
  documented fallback for troubleshooting a stuck reconciliation — not
  delete it, since an operator still needs a way to inspect or intervene
  directly.

**Non-Goals:**

- Flux image automation/promotion, SOPS, External Secrets Operator,
  cert-manager, Vault, Argo CD, automatic Cloudflare DNS management, or
  multi-cluster GitOps — none of these are needed for a single K3s node
  reconciling a handful of self-owned portfolio repositories, and each adds
  its own credential/controller surface this platform doesn't need yet.
- Hardened, hostile multi-tenant isolation. The least-privilege
  `flux-deployer` Role narrows the *blast radius* of a mistake or a
  compromised project repository; it does not turn this single K3s node
  into a platform safe for untrusted tenants, consistent with
  `docs/401-k3s-setup.md §4.4`'s existing framing.
- A CI/CD credential path from a project's GitHub Actions into this
  cluster. Normal CI publishes an image to GHCR; normal CD is Flux noticing
  a Git change. No project workflow gets a kubeconfig, ServiceAccount
  token, or SSH access as part of this change.
- Rewriting `docs/101-architecture.md`'s ownership table structure or its
  other non-goals — only the "GitOps" exclusion and the Cluster-layer
  ownership row need updating for consistency with the capabilities this
  change adds.

## Decisions

**Split Flux content into a new `docs/402-flux-gitops.md`, not an extension
of `docs/401-k3s-setup.md`.**
Alternative considered: keep everything in `401`, next to the existing
tenancy-foundations section it replaces. Rejected because `401` already
covers installation, verification, Origin TLS, tenancy foundations, and
kubeconfig handling; adding Flux installation, tenancy, onboarding
generation, and TLS platform integration on top would make one file cover
both "install the cluster" and "operate a GitOps platform on it" — two
different operator sessions in practice. `402` sits between K3s
installation (`401`) and administration (`501`) in the existing `4xx`
numbering, matching `docs/101-architecture.md`'s stated file-ordering
convention (ascending numeric order is the operator's run order).

**The onboarding "render" step is a real, tracked local script; "apply,"
"status," and "export" stay documented operator commands, not scripts.**
Alternative considered: implement all four (`render-project-onboarding`,
`apply-project-onboarding`, `project-status`, `export-deployment-target`)
as tracked scripts, matching the original proposal's shape. Rejected for
three of the four: `apply-project-onboarding` would need to invoke
`kubectl`/`flux apply` against the live cluster, and `project-status` would
need to query live Flux/RBAC/quota state — both trip
`scripts/validate.sh`'s `PROHIBITED_REMOTE_PATTERN` gate, which already
exists specifically to keep tracked scripts from touching the Kubernetes
API (see `scripts/update-k3s-lb-source-ranges.sh`'s own header comment for
the established pattern: compute/render locally, apply as a separate
documented human step). `render-project-onboarding` only needs the
project-onboarding YAML input and template logic — no cluster
access — so it can be a real script, following the same
"render-then-apply" split `sync-k3s-lb-source-ranges` already established
for the Traefik LoadBalancer source-range patch. `export-deployment-target`
is reconsidered as **not a live-cluster query**: since the render step
already derives every value the descriptor needs (namespace names, Flux
object names, tracked branch) from the same onboarding config, the
descriptor is generated as an output of the render step itself, not a
separate script querying the cluster afterward — this also directly
prevents the drift the original proposal's §20 worried about, since there
is only one source of the values instead of two.

**`project-status`'s live-cluster checks stay a documented `kubectl`/`flux`
command sequence in `docs/501-administration.md`, not a script.**
This is the acceptance-gate content from the original proposal (Flux
health, RBAC `auth can-i` boundary checks, quota/LimitRange presence, TLS
Secret/TLSStore resolution, registry-secret presence/type). It reads live
cluster state, so it follows the same human-run pattern as every other
verification block in this doc set (e.g. `docs/401-k3s-setup.md §4.3`,
`docs/501-administration.md §5.3`) rather than becoming a new kind of
tracked automation.

**Traefik's `default` TLSStore replaces the per-namespace Secret copy,
with an explicit fallback if the installed Traefik/CRD version can't
support it.**
Alternative considered: keep copying the Secret per namespace (status quo)
but document it once as a reusable snippet. Rejected — it does not remove
the actual problem (private key material duplicated into every project
namespace, and every new project needing the copy step repeated) that
motivates this change. The design instead makes the platform-owned
`edge/cloudflare-origin-cert` Secret authoritative via a `TLSStore` named
`default`, which Traefik applies across entrypoints regardless of the
namespace it's defined in. Because this depends on the K3s-bundled Traefik
version actually supporting a cross-namespace default TLSStore the way the
proposal assumes, `docs/402-flux-gitops.md` must include a verification
step against the installed version *before* removing the per-namespace-copy
instructions, and keep the copy-based approach documented as an explicit,
clearly-labeled fallback if verification fails — this is a "SHOULD hold,
verify before relying on it" situation, not a fact this design can assert
without checking the live installation.

**Least-privilege `flux-deployer` Role scope: `deployments.apps`,
`services`, `ingresses.networking.k8s.io` get full reconciliation verbs;
`replicasets.apps`/`pods` get read-only; everything else (Secrets, RBAC
objects, Nodes, Namespaces, ClusterRoles) is denied by omission.**
Alternative considered: keep the existing `resources: ["*"]`/`verbs: ["*"]`
Role but bind it only to Flux's impersonated ServiceAccount instead of a
human-facing deployer. Rejected — Flux reconciling under a still-broad Role
means a compromised or mistaken manifest in a project's Git repository can
still read every Secret in its own namespace (including another
onboarding's registry pull credential, if ever colocated) or modify RBAC.
Scoping to exactly the object kinds Flux needs to create/update for a
stateless Stage 1 workload (Deployment/Service/Ingress) keeps the
blast radius of a bad manifest bounded to what a human would review anyway.
A project needing a wider resource kind (a `CronJob`, a `PersistentVolumeClaim`)
extends its own namespace's Role deliberately — the onboarding generator
does not need to anticipate every future kind up front.

## Risks / Trade-offs

- **[Risk] Flux becomes a second thing that can break independently of
  K3s, and an operator unfamiliar with `flux`/toolkit CRDs has a new
  failure mode to diagnose** → Mitigation: `docs/501-administration.md`
  documents Flux health inspection, manual reconciliation, and
  suspend/resume as first-class administration tasks, and the direct
  `kubectl`/`helm` fallback in `docs/701-workload-handoff.md` remains
  available so a stuck reconciliation doesn't block an operator from
  intervening directly.
- **[Risk] The `default` TLSStore approach may not be supported by the
  exact K3s-bundled Traefik version/CRDs at implementation time, silently
  breaking TLS for every project at once instead of failing per-namespace**
  → Mitigation: `docs/402-flux-gitops.md` requires verifying
  `TLSStore`/`default`-certificate support against the installed version
  before removing the per-namespace-copy fallback from the documentation,
  and keeps that fallback documented and explicitly labeled rather than
  deleted.
- **[Risk] A least-privilege Role that's too narrow blocks a legitimate
  future workload need (e.g. a `CronJob` or `PersistentVolumeClaim`) and
  looks like a bug rather than a deliberate boundary** → Mitigation: the
  denial list and its rationale are documented explicitly (least privilege
  for the *current* Stage 1 stateless workload, not a permanent ceiling),
  and `docs/701-workload-handoff.md` states that widening a namespace's own
  Role is the project's own deliberate, reviewed step — same pattern as
  the existing quota-resize checkpoint in `§7.5`.
- **[Trade-off] This is a breaking change for the one existing documented
  procedure (`§7.6`'s direct apply), even though no real project has been
  onboarded yet** → Accepted: `docs/roadmap.md` and the existing changes
  under `openspec/changes/archive/` show no project has been deployed under
  the old procedure yet, so there is no live workload or namespace this
  change needs to migrate — see Migration Plan.

## Migration Plan

No live project namespace exists yet under the current
`kubectl apply`/`helm install` + per-namespace Origin CA copy procedure
(`docs/roadmap.md`; no workload-handoff change has been archived as
"deployed"), so there is no in-place migration of running workloads. The
sequencing for implementation is:

1. Install and verify Flux (`flux-gitops-platform`) on the existing,
   already-verified K3s installation — additive, does not touch the
   existing `edge`/`admin` namespaces or Headlamp.
2. Verify (or fall back per the TLSStore decision above) the platform
   `default` TLSStore before removing the per-namespace Origin CA copy
   instructions from `401`/`701`.
3. Add the onboarding render script and the `flux-deployer` least-privilege
   RBAC pattern, replacing the broad tenancy Role example in
   `docs/401-k3s-setup.md §4.4`.
4. Update `docs/701-workload-handoff.md` and
   `docs/501-administration.md` to reflect the new normal path and Flux
   administration; keep the direct `kubectl`/`helm` procedure as a labeled
   fallback rather than deleting it.
5. Update `docs/101-architecture.md`'s non-goals and Cluster-layer
   ownership row for consistency.

**Rollback**: documentation-only plus one local-only script; reverting the
commit(s) fully reverts the guidance. If Flux was already installed on a
real host by the time a rollback is needed, `docs/402-flux-gitops.md`'s
removal procedure (`flux uninstall` equivalent, verified against CRD/pod
cleanup) is the documented path back to the pre-Flux `401`/`701` procedure,
which this change does not delete, only demotes to fallback status.

## Open Questions

- Which Flux controllers beyond `source-controller` and
  `kustomize-controller` does this platform actually need? The proposal
  assumes only those two; `notification-controller` (for Flux's own
  alerting) is a plausible addition but is deliberately left undecided
  here rather than assumed, per the proposal's out-of-scope list (no image
  automation controller).
  - Install only source-controller and kustomize-controller. notification-controller is deferred until alerting or webhook-triggered reconciliation is explicitly required.
- Does the K3s-bundled Traefik version at implementation time actually
  support a `default`-named `TLSStore` resolving across namespaces as
  designed? This must be verified against the real installed version
  before `docs/402-flux-gitops.md` is finalized — see the TLSStore
  decision and its associated risk above.
  - Preferred: Traefik TLSStore/default backed by the existing platform-owned Cloudflare Origin CA Secret.
  - If needed, verify the actual K3s-bundled Traefik deployment, CRDs, providers, RBAC and behavior on the real cluster.
