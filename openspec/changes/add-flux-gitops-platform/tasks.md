## 1. New Flux GitOps documentation file

- [x] 1.1 Create `docs/402-flux-gitops.md` following the existing
      `docs/4xx`-numbering convention (`docs/101-architecture.md`'s
      "Layers and ownership" table), opening with the same
      reviewed-date/cross-reference header style as `401-k3s-setup.md`.
- [x] 1.2 Add `docs/402-flux-gitops.md` to `scripts/validate.sh`'s
      `DOC_FILES` array and to the markdownlint file list.
- [x] 1.3 Insert a new roadmap phase for Flux GitOps between the existing
      Phase 5 (Single-node K3s) and Phase 6 (Private cluster
      administration) in `docs/roadmap.md`, renumbering the phases after
      it.
- [x] 1.4 Add a "Flux" section to `docs/801-references.md` citing Flux's
      primary documentation, with a recorded review date.

## 2. Flux platform installation (`flux-gitops-platform`)

- [x] 2.1 Select and record an explicit, reviewed Flux release in
      `docs/402-flux-gitops.md`, matching the placeholder-version pattern
      already used for K3s (`401 §4.1`) and Helm (`501`'s "Installing the
      Helm CLI").
- [x] 2.2 Document Flux installation into a dedicated `flux-system`
      namespace, installing only `source-controller` and
      `kustomize-controller` (per design.md's Open Questions — no image
      automation controller), with no application credentials required at
      install time.
- [x] 2.3 Document installation verification commands
      (`flux check`, `kubectl get pods -n flux-system`,
      `kubectl get crd | grep toolkit.fluxcd.io`), reviewed against the
      pinned release chosen in 2.1.
- [x] 2.4 Document Flux upgrade and rollback procedures.
- [x] 2.5 Document Flux removal/recovery procedures, matching the
      uninstall/recreate pattern already used in
      `401-k3s-setup.md §4.6`.
- [x] 2.6 Document the ServiceAccount-impersonation tenancy model
      (`Kustomization.spec.serviceAccountName`) and state explicitly that
      project reconciliation never uses the Flux controllers' own
      privileges or cluster-admin.

## 3. Platform-owned Origin TLS via Traefik default TLSStore

- [x] 3.1 Verify whether the installed K3s-bundled Traefik version/CRDs
      support a `TLSStore` named `default` resolving across namespaces
      (design.md's TLSStore decision and risk) — record the finding and
      version checked.
- [x] 3.2 If supported: replace `docs/401-k3s-setup.md`'s "Origin TLS for
      public ingress" section's per-namespace-copy instruction with the
      platform-owned `edge/cloudflare-origin-cert` Secret plus a
      `TLSStore` named `default` referencing it, and state that a
      project's `Ingress` requests TLS without holding or managing the
      certificate.
- [x] 3.3 If unsupported: document the fallback (operator-created,
      namespace-local TLS Secret copies, never committed, never created by
      `flux-deployer`) as the explicit, dated, labeled current path, and
      note the condition under which 3.2 should be revisited.
- [x] 3.4 Update `docs/701-workload-handoff.md §7.6`'s "Copying the Origin
      CA Secret into the project's namespace" subsection to match whichever
      of 3.2/3.3 applies — remove it entirely if 3.2 applies.

## 4. Project onboarding generator (`project-gitops-onboarding`)

- [x] 4.1 Define the project-onboarding YAML input schema (project
      name/repository/branch, per-environment name/namespace/manifest
      path, ingress hostnames, quota profile) in `docs/402-flux-gitops.md`,
      and confirm it has no field for any excluded infrastructure
      credential or address.
- [x] 4.2 Write `scripts/render-project-onboarding` (or equivalent),
      local-only per `AGENTS.md`/`scripts/validate.sh`'s
      `PROHIBITED_REMOTE_PATTERN` check — it MUST NOT invoke `kubectl`,
      `flux`, `helm`, `ssh`, or `tailscale` — that reads the onboarding
      input and renders, per environment: `namespace.yaml`,
      `serviceaccount.yaml`, `role.yaml`, `rolebinding.yaml`,
      `limitrange.yaml`, `resourcequota.yaml`, `gitrepository.yaml`,
      `flux-kustomization.yaml`.
- [x] 4.3 Extend the render script (or a companion local-only step) to emit
      the sanitized `deployment-target.yaml` descriptor from the same
      onboarding input, so descriptor values never drift from the rendered
      platform resources.
- [x] 4.4 Write the least-privilege `flux-deployer` Role template (verbs
      per resource kind from the `project-gitops-onboarding` spec's
      "least-privilege flux-deployer identity" requirement), replacing the
      `resources: ["*"]`/`verbs: ["*"]` `project-<name>-editor` Role example
      in `docs/401-k3s-setup.md §4.4`.
- [x] 4.5 Document the apply step as an explicit, separate, human-run
      `kubectl apply -f <rendered-dir>/` command in `docs/402-flux-gitops.md`
      — not part of the render script — so an operator applies only what
      they reviewed.
- [x] 4.6 Add `shellcheck`/`shfmt` coverage for the new render script to
      `scripts/validate.sh`'s existing shell-file discovery (already
      globs `scripts/*.sh` — confirm the new script matches that pattern
      or is added explicitly).

## 5. Acceptance gate and status reporting

- [x] 5.1 Document the acceptance-gate command sequence in
      `docs/402-flux-gitops.md` (Flux health, project `GitRepository`/
      `Kustomization` readiness, `kubectl auth can-i` RBAC boundary checks
      in both directions, quota/LimitRange presence, TLS resolution,
      registry-secret presence/type without printing contents) — as
      documented human-run `kubectl`/`flux` commands, not a tracked script
      (design.md's decision).
- [x] 5.2 Cross-reference the acceptance gate from the onboarding procedure
      as the required step before a deployment-target descriptor is shared
      with a project.

## 6. Administration updates (`docs/501-administration.md`)

- [x] 6.1 Cross-reference the Flux CLI installation from
      `docs/402-flux-gitops.md` (installed there, not here, since `402`
      runs before `501` in operator run-order and needs the CLI for its
      own `flux install`/`flux check` steps — the same reasoning that
      keeps Helm's CLI install inside `501` itself, next to its first use
      for Headlamp).
- [x] 6.2 Document Flux health inspection and reconciliation-status
      commands.
- [x] 6.3 Document manual reconciliation (`flux reconcile source git`/
      `flux reconcile kustomization`) for troubleshooting.
- [x] 6.4 Document suspend/resume procedures for a project's
      `GitRepository`/`Kustomization`.
- [x] 6.5 Document Flux controller upgrade and recovery, cross-referencing
      §2.4/2.5 of this task list.
- [x] 6.6 Confirm Headlamp's existing scoped, read-only `ClusterRole`
      (`501 §5.2`) is unaffected by this change — Flux CRDs are readable
      under the existing wildcard-free scoped rules only if explicitly
      added; note whether Headlamp should observe Flux resources
      (`GitRepository`/`Kustomization`) and, if so, add the specific
      `toolkit.fluxcd.io` resource kinds to `headlamp-scoped` with
      read-only verbs only.

## 7. Workload handoff updates (`docs/701-workload-handoff.md`)

- [x] 7.1 Update §7.1's platform-supplies list to include the Flux
      `GitRepository`/`Kustomization`, `flux-deployer` RBAC, and the
      deployment-target descriptor.
- [x] 7.2 Update §7.3's consuming-project checklist: "Explicit versions"
      now requires an immutable image digest, not just a pinned tag.
- [x] 7.3 Rewrite §7.6 as two clearly labeled paths: the normal path
      (reviewed Git change reconciled by Flux) and the fallback path (the
      existing direct `kubectl apply`/`helm install`/`helm upgrade`
      procedure, relabeled as operator troubleshooting only).
- [x] 7.4 Update §7.7's platform readiness smoke test to exercise the
      Flux-reconciled path (or explicitly note it still exercises the
      fallback path directly, and why that remains a valid edge-boundary
      check).

## 8. Cross-document consistency

- [x] 8.1 Update `docs/101-architecture.md`'s non-goals list to remove
      "GitOps" from the excluded-items list.
- [x] 8.2 Update `docs/101-architecture.md`'s "Layers and ownership" table
      Cluster row to mention Flux, and its Guidance column to include
      `docs/402-flux-gitops.md`.
- [x] 8.3 Re-read `docs/701-workload-handoff.md §7.1`'s ownership boundary
      and `docs/101-architecture.md`'s non-goals together; confirm the
      Flux additions read as platform-owned infrastructure, not as this
      repository deploying a portfolio application.

## 9. Verification

- [x] 9.1 Run `scripts/validate.sh` and confirm it passes with the new
      documentation, the new script (if added), and the `DOC_FILES`/lint
      list updates in place.
- [x] 9.2 Read `docs/401-k3s-setup.md`, `docs/402-flux-gitops.md`,
      `docs/501-administration.md`, and `docs/701-workload-handoff.md`
      together top to bottom and confirm an operator could go from
      "K3s installed and verified" to "a second project's deployment
      target descriptor handed off" using only these sections.
- [x] 9.3 Confirm no tracked file introduced by this change contains a
      real infrastructure identifier, credential, or private key, per
      `docs/secrets.md` and `scripts/validate.sh`'s existing checks.

## 10. Follow-up: host command form and operator cheatsheet

- [x] 10.1 Correct every `flux`/`kubectl` command in `docs/402-flux-gitops.md`,
      `docs/501-administration.md` §5.6, and `docs/701-workload-handoff.md`
      to the on-host form (`sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml
      ...`, `sudo kubectl ...`), matching `/etc/rancher/k3s/k3s.yaml` being
      root-owned mode `0600`; leave the pre-existing operator's-own-device
      commands (`501 §5.4`, `701`'s fallback-path apply block) unchanged
      since those use a separately copied, user-owned kubeconfig.
- [x] 10.2 Add `docs/802-cheatsheet.md`: a task-grouped quick reference
      (cluster health, Flux, Headlamp token generation, pod/application
      logs, Traefik web-traffic logs including how to enable the
      per-request access log, LoadBalancer/`loadBalancerSourceRanges`
      status, RBAC `auth can-i`, namespace/quota inspection, Secret
      existence/type checks, Cloudflare edge verification, systemd service
      status) plus a runnable `scripts/render-project-onboarding.sh` usage
      example. Wire it into `scripts/validate.sh`'s `DOC_FILES` and
      `README.md`'s project guide index (which was also missing `402`).
- [x] 10.3 Fix the `<project-namespace>` (hyphenated) placeholder bug found
      in `501 §5.6` and `802` during this follow-up — `validate.sh`'s
      `check_markdown_shell_blocks` only substitutes `<[A-Za-z0-9_]+>`
      placeholders, so a hyphen leaks through as literal shell syntax and
      fails `bash -n`; replaced with `<PROJECT_NAMESPACE>` throughout,
      matching the all-caps/underscore placeholder convention used
      everywhere else in this repository.
