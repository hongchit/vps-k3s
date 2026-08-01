## Context

`docs/401-k3s-setup.md` §4.4 shows `namespace-template.yaml` — a
per-project `Namespace`/`ServiceAccount`/`Role`/`RoleBinding`/
`LimitRange`/`ResourceQuota` bundle — with the explicit framing "not a
deployment this repository performs," but gives no `kubectl apply` command
and no way to confirm it worked. `docs/701-workload-handoff.md` §7.3 is a
checklist of properties a project's deployment must satisfy (explicit
versions, resource bounds, secret handling, ingress classification, etc.)
but assumes the reader already knows the mechanics of getting a workload
running — there is no procedural walkthrough anywhere in this repository
connecting "namespace exists" to "workload is running and verified." An
operator asked directly how to do this and there was no doc to point to.

This repository has a firm, repeatedly-stated boundary: it never deploys
the Python application, its database, or its observability stack
(`101-architecture.md`'s non-goals; `701`'s own opening line: "it does not
deploy any application, database, or observability workload itself").
That boundary is about **execution**, not about **documentation** — this
repository already documents plenty of human-run procedures it doesn't
execute itself (every Linode/Tailscale/K3s step in this doc set follows
that same pattern: documented, human-run, never scripted by this repo).
The gap here is that this particular procedure — deploying a workload —
was never documented at all, unlike every other phase.

## Goals / Non-Goals

**Goals:**

- Close the `namespace-template.yaml` gap: apply command + verification,
  matching the pattern already used elsewhere in this doc set (e.g. the
  Origin CA Secret creation in 401's "Origin TLS for public ingress").
- Document the generic procedure, config-object shapes, and commands for
  deploying a workload into an already-provisioned project namespace —
  applicable to any consuming project, not specific to the Python
  portfolio project's actual architecture.
- Keep every project-specific decision (image, chart, database choice,
  versions) exactly where §7.1 already places it: the consuming project's
  own responsibility.
- Make the new content read as *procedure a human follows*, in the same
  voice as the rest of this repository — not as a script or automation
  this repository performs.

**Non-Goals:**

- Writing or committing any actual project manifest, Helm chart, or
  `values.yaml` — this repository holds no workload configuration for any
  specific project, before or after this change.
- Choosing or documenting PostgreSQL/pgvector, Kestra, Prometheus, or
  Grafana specifics — those remain entirely the Python project's decisions
  per §7.1, referenced but not defined here.
- Automating any part of deployment with a repository script — every
  command in the new section stays a documented human step, consistent
  with `AGENTS.md`'s execution boundary.
- Revising `101-architecture.md`'s ownership table or non-goals list —
  they remain accurate as written; this change adds documentation
  *within* the existing "namespace/RBAC/quota foundations" ownership this
  repository already claims, plus generic procedural guidance that doesn't
  shift what the platform itself performs.

## Decisions

**Place the new procedure in `701-workload-handoff.md`, as a new section
after the existing §7.3 checklist, not in `401-k3s-setup.md` or a new
file.**
Alternative considered: extend `401-k3s-setup.md` §4.4 itself to cover the
full deployment procedure, since that's where the namespace template
lives. Rejected because §4.4 is explicitly platform-layer content (per
`101-architecture.md`'s ownership table: "Cluster... namespaces/RBAC/
quotas") — the *deployment* procedure is workload-layer content by the
same table ("Workload... contract only; deployment lives in the Python
project"). Keeping the boundary in the same place the architecture doc
already draws it means a reader who trusts that table doesn't need to
re-learn a different boundary for this specific addition. `701` also
already owns §7.3's checklist, which the new procedure directly serves
("Verification" checklist item becomes concrete once the procedure exists
to point to).

**Document config-object *shapes* (what kinds of objects, what they
reference) rather than a filled-in example manifest.**
Alternative considered: include a complete example Deployment/Service/
IngressRoute YAML, parallel to how `401-k3s-setup.md`'s
`namespace-template.yaml` is a concrete, copy-adaptable example. Rejected
for workload manifests specifically: unlike the namespace template (which
this repository does own and provision), a Deployment/Service/Ingress is
entirely the consuming project's to design, and a concrete example risks
being read as this repository's recommended workload architecture — which
would blur exactly the ownership line §7.1 draws. Instead, the new section
names the object *kinds* a project will need (Deployment or StatefulSet,
Service, Ingress/IngressRoute, Secret, optional PVC) and what each must
reference from the platform (the project's own namespace and quota, the
`edge/cloudflare-origin-cert` Secret for TLS, its own `ServiceAccount` from
the namespace template) without prescribing their contents.

**Show the generic apply commands
(`kubectl apply -f <project-manifest-dir>/ -n project-<name>` and the
Helm equivalent) as commands the *project maintainer* runs against the
cluster, using access already established in `501-administration.md` (own
`kubectl`/k9s per 5.4, or a project-scoped kubeconfig context) — not a new
access mechanism.**
Alternative considered: introduce a CI/CD or GitOps deployment path.
Rejected — out of scope per `101-architecture.md`'s non-goals ("no GitOps"
is not listed as a non-goal verbatim, but a full CI/CD pipeline is a
distinct, much larger platform decision this project has not made and
this change should not smuggle in via a documentation addition). The
existing operator/administrator access path (kubectl, k9s, or Headlamp)
is sufficient and already documented.

## Risks / Trade-offs

- **[Risk] The new section reads as if this repository deploys
  workloads, contradicting its own stated boundary** → Mitigation: the new
  section opens with an explicit restatement of the boundary (this is
  guidance the operator/project maintainer follows; no repository script
  performs it), mirroring the phrasing already used for every other
  human-run section in this doc set.
- **[Risk] Documenting generic object shapes still nudges a specific
  architecture (e.g. implying every project needs exactly one Deployment)**
  → Mitigation: explicitly note these are the *common* shapes, not a
  requirement — a project may need a StatefulSet instead of a Deployment,
  multiple Services, etc.; the procedure describes the platform-provided
  scaffolding a project's workload objects must fit within (namespace,
  quota, ingress secret), not the workload's own architecture.
- **[Trade-off] `701-workload-handoff.md` grows from a pure contract
  document into a contract-plus-procedure document** → Accepted: the
  document's own title is "Portfolio Workload Handoff," and a handoff
  without a procedure is incomplete; the checklist and procedure are
  complementary, not redundant.

## Migration Plan

Documentation-only change; no host or cluster state to migrate. An
operator who has already provisioned a project namespace under the old
(incomplete) §4.4 doesn't need to redo anything — the fix only adds the
apply command and verification step for future use.

**Rollback**: none needed — reverting the doc change has no effect on any
already-running namespace or workload.
