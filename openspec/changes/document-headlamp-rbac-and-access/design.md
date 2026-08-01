## Context

`docs/501-administration.md` section 5.2 currently reads (abbreviated):

```bash
helm install headlamp headlamp/headlamp \
  --namespace admin \
  --version "<HEADLAMP_CHART_VERSION>" \
  --set image.tag="<HEADLAMP_APP_VERSION>" \
  --set service.type=ClusterIP \
  --set serviceAccount.create=true \
  --set serviceAccount.name=headlamp
```

followed by prose claiming scoped RBAC "covering only the resources this
platform's administration workflows need (viewing nodes/pods/events across
namespaces, and edit access within `project-*`/`admin`/`edge` namespaces)",
a `ClusterRole`/`ClusterRoleBinding` YAML block granting only
`get`/`list`/`watch`, and no command applying that YAML. The upstream
Headlamp chart (`kubernetes-sigs/headlamp`) defaults
`clusterRoleBinding.create=true` bound to `cluster-admin`; the doc's `helm
install` never overrides this, so the deployed release actually has *two*
bindings once an operator manually applies the shown YAML: the chart's own
`cluster-admin` binding (untouched) and the new `headlamp-scoped-binding`
(additive, not a replacement) — the net effect is still cluster-admin.
This was caught by tracing an actual deployment against the doc, not by
inspection alone.

This change's `helm install` edits land on the same command block the
sibling `document-helm-cli-install` change is also editing (that change
adds `sudo -H` and `--kubeconfig /etc/rancher/k3s/k3s.yaml`, discovered
from the same real deployment). Both changes are still unapplied planning
artifacts at the time this design is written.

## Goals / Non-Goals

**Goals:**

- Make the chart's default `cluster-admin` binding never get created, so
  the scoped RBAC is the *only* RBAC Headlamp's ServiceAccount has.
- Make every YAML block in this flow that needs applying show the command
  that applies it.
- Make the doc's prose accurately describe what its own manifests grant —
  no claims the manifest doesn't back up.
- Give the operator a complete, working path from "Helm install finishes"
  to "I am logged into Headlamp in a browser," which does not exist today.
- Make the difference between the `6443` (Kubernetes API, kubectl/k9s) and
  `443` (Headlamp UI, `tailscale serve`) tailnet paths explicit, since both
  are covered by the same ACL grant list in
  [301-hardening-bootstrap.md](../../../docs/301-hardening-bootstrap.md#4-define-the-directional-acl-grant)
  and easy to conflate.
- Give the operator concrete, expected-result-bearing checkup steps to
  confirm all of the above actually worked, both from a browser and from
  the command line — and make that checkup span both the K3s layer (401)
  and the administration layer (501) in one consolidated pass, with
  Headlamp-UI visual equivalents for the checks that have one, so the
  operator also confirms Headlamp itself is trustworthy, not just
  reachable.

**Non-Goals:**

- Re-litigating or duplicating `document-helm-cli-install`'s `sudo -H`/
  `--kubeconfig` fix — this change only needs to converge with it (see
  Decisions).
- Building the per-namespace edit-level RBAC for onboarded portfolio
  projects — that remains
  [701-workload-handoff.md](../../../docs/701-workload-handoff.md)'s
  responsibility, referenced but not defined here.
- Changing the Headlamp chart/app version pinning process.
- Adding any new automation (script, systemd unit) beyond what section 5
  already documents (the existing `headlamp-port-forward.service` and
  `tailscale serve` steps are reused as-is).

## Decisions

**Disable the chart's default binding with `--set
clusterRoleBinding.create=false`, keep `serviceAccount.create=true`, and
keep applying the project's own `headlamp-scoped` `ClusterRole`/
`ClusterRoleBinding` exactly as already written.**
Alternative considered: leave the chart's default binding in place and
just note in the manifest that it needs to be deleted afterward with
`kubectl delete clusterrolebinding headlamp`. Rejected because that
introduces a stateful cleanup step, and RBAC and delete-order matter (the
binding must not exist even transiently once real users can reach the
service) — passing `clusterRoleBinding.create=false` at install time means
it is simply never created, no cleanup dependent on ordering or operator
memory.

**Apply the scoped RBAC via a heredoc (`sudo k3s kubectl apply -f -
<<'EOF' ... EOF`), not a separately-created file.**
Alternative considered: instruct the operator to save the YAML to a file
(e.g. `headlamp-rbac.yaml`) and `apply -f headlamp-rbac.yaml`. Rejected
because this project keeps host state minimal and doesn't otherwise ask
the operator to manage loose YAML files on the VPS outside what K3s itself
writes — every other manifest applied in this doc set is either a remote
URL (`601-maintenance.md`) or inline. A heredoc keeps the YAML inline in
the doc (so it stays reviewable in this repo) while still being directly
copy-paste-runnable.

**Fix the RBAC-claim prose by narrowing it to what the manifest grants,
rather than expanding the manifest to match the prose's "edit access"
claim.**
Alternative considered: add namespace-scoped `Role`/`RoleBinding` objects
granting edit verbs in `project-*`/`admin`/`edge`, so the prose becomes
true instead of the other way around. Rejected for this change: which
namespaces exist and what edit-level access Headlamp needs there is
exactly the per-project onboarding decision
[701-workload-handoff.md](../../../docs/701-workload-handoff.md) already
owns, and `project-*` namespaces don't necessarily exist yet at the point
in Phase 6 this section runs. Narrowing the prose keeps this fix accurate
today without inventing namespace-scoped RBAC ahead of the projects that
would need it.

**Put the combined K3s+administration checkup in 5.3, as one consolidated
pass, rather than a new standalone section.**
Alternative considered: add a new top-level section (e.g. "5.6 Full
platform verification") separate from 5.3. Rejected because 5.3 is already
the natural "verify what section 5 just did" checkpoint, and the operator
reaches it only after both 401 (K3s) and 501 (administration, including
Headlamp) are complete — the same point in reading order a genuinely
combined checkup needs. Splitting it into a second section would just
create two verification checkpoints an operator has to remember to run,
for no benefit; 4.3 keeps its own K3s-only checks for the case where an
operator wants to verify K3s alone right after installing it (e.g. before
even starting section 5), and 5.3 cross-references those same checks
rather than duplicating them, then adds the administration-layer and
UI-parity checks on top.

**Add Headlamp-UI equivalents only for the checks that have a natural
visual counterpart (nodes, workloads/pods, namespaces), not for every 4.3
check.**
Alternative considered: give every 4.3 check (including DNS resolution,
datastore type, and secrets-encryption status) a Headlamp-UI equivalent.
Rejected — Headlamp's UI doesn't expose DNS resolution tests or
secrets-encryption rotation status at all (those are cluster-internal/API
checks with no natural UI surface), so manufacturing a UI step for them
would be busywork, not a real check. The three that do have a genuine UI
view (Nodes, Workloads/Pods, Namespaces) are exactly the ones worth
cross-validating, since their value is specifically "does Headlamp
accurately show me what kubectl already told me" — a trust check on
Headlamp itself, not a new fact about the cluster.

**Document the `6443` vs. `443` distinction as a standalone note, not a
restructuring of section 5's flow.**
Placed directly after "Publishing Headlamp over Tailscale," where both
paths are freshest in the reader's mind (5.4's `kubectl`/`6443` path comes
later in reading order but is already live from
[401-k3s-setup.md](../../../docs/401-k3s-setup.md)'s kubeconfig handoff).
A short explanatory paragraph is enough; no diagram or new section is
warranted for two sentences of clarification.

**Reconcile with `document-helm-cli-install` by specifying the final
combined command in this change's tasks, not by re-deciding its `sudo -H`/
`--kubeconfig` choice.**
Both changes edit the same `helm install` line. Rather than have one
change silently overwrite the other's edit depending on apply order, this
change's `tasks.md` states the exact final command (all flags from both
changes present at once) so whichever change is applied second reconciles
against a known target rather than against whatever the first change left
behind. This is documentation-only coordination — no runtime dependency
mechanism is needed since these are Markdown edits, not code.

## Risks / Trade-offs

- **[Risk] An operator who already deployed Headlamp under the old
  (buggy) instructions has a live `cluster-admin` binding today** →
  Mitigation: covered explicitly in Migration Plan below — this is not a
  "no action needed" documentation fix like the Helm CLI change; it
  requires an operator to actually remove the stale binding on any
  already-deployed host.
- **[Risk] `clusterRoleBinding.create=false` is a chart-version-specific
  value name** → Mitigation: the doc already carries an explicit
  `<HEADLAMP_CHART_VERSION>` placeholder and instructs checking the
  current chart docs at implementation time (per 5.2's existing text); the
  same check now also covers confirming this value name is still current
  before recording it.
- **[Trade-off] The verification section grows noticeably longer** →
  Accepted: this project's stated style requires human-run commands to
  include verification and failure handling, and a step that grants
  cluster RBAC and public-facing (tailnet) UI access is exactly the kind
  of step that warrants a thorough, testable checkup rather than a single
  "looks fine" check.

## Migration Plan

1. **New deployments**: follow the corrected section 5.2 in order; the
   default binding is never created, so there is nothing to clean up
   afterward.
2. **Already-deployed hosts** (deployed under the pre-fix instructions):
   after applying the doc fix, an operator must explicitly remove the
   stale default binding and re-verify:
   ```bash
   sudo k3s kubectl get clusterrolebinding | grep headlamp
   sudo k3s kubectl delete clusterrolebinding headlamp
   ```
   (exact default binding name depends on the chart version — confirm via
   the `get` command's output before deleting), then re-run the new 5.3
   checkup steps to confirm only `headlamp-scoped-binding` remains.
3. Apply the `document-helm-cli-install` change's `sudo -H`/`--kubeconfig`
   fix and this change's `--set clusterRoleBinding.create=false` fix
   together (order doesn't matter — see Decisions) so the final command
   block matches this change's `tasks.md`.

**Rollback**: none needed at the documentation level. At the cluster
level, if the scoped RBAC turns out to be too narrow for a legitimate
admin workflow, the operator can temporarily re-apply a broader binding by
hand while diagnosing — this project's existing "prefer explicit,
reviewed changes over automation" posture applies here too, so no
automated rollback path is introduced.

## Open Questions

- Should the doc also show how to rotate/invalidate a leaked Headlamp
  token before its natural ~1-hour expiry (e.g. via ServiceAccount token
  request API constraints, or deleting/recreating the ServiceAccount)?
  Default answer for this change: no — the short default lifetime already
  bounds exposure, and adding revocation tooling is disproportionate to a
  documentation-completeness fix; revisit only if this project later adds
  a longer-lived token pattern.
