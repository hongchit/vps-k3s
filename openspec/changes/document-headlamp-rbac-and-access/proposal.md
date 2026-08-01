## Why

An actual Headlamp deployment against `docs/501-administration.md` section 5
surfaced six correctness/completeness gaps: the documented `helm install`
never disables the chart's default cluster-admin-equivalent binding, so the
separately-shown scoped RBAC is additive rather than a replacement; that
RBAC YAML has no apply command; its prose claims edit access the manifest
doesn't grant; nothing distinguishes the Kubernetes API's `6443` tailnet
path from Headlamp's `443` UI path; there is no documented token-login
step at all; and the `helm` commands still need the `sudo -H`/`--kubeconfig`
fix tracked in the sibling `document-helm-cli-install` change. Left as-is,
an operator following this section ends up with a Headlamp instance that
still has effective cluster-admin access despite the doc's own stated
intent, and no way to actually log in once it's running.

## What Changes

- Add `--set clusterRoleBinding.create=false` to the documented `helm
  install headlamp ...` command so the chart's default `cluster-admin`
  `ClusterRoleBinding` is never created, making the scoped
  `headlamp-scoped-binding` shown right after it the *only* binding —
  a replacement, not an addition.
- Add the missing `sudo k3s kubectl apply -f - <<'EOF' ... EOF` command
  around the `headlamp-scoped` `ClusterRole`/`ClusterRoleBinding` YAML, so
  the manifest is actually applied, not just shown.
- Correct the prose immediately before that YAML: it currently claims the
  manifest grants "edit access within project-\*/admin/edge namespaces,"
  which the manifest (all `verbs: ["get", "list", "watch"]`) does not:
  restate it as cluster-wide read-only, consistent with the very next
  paragraph, which already correctly defers edit access to per-project
  onboarding.
- Add an explicit note distinguishing the two independent tailnet access
  paths in section 5: kubectl/k9s (5.4) reach the Kubernetes API server
  directly on `6443`; a browser reaches Headlamp's UI on `443` via
  `tailscale serve`, and Headlamp's own pod talks to the API server
  in-cluster (never via the tailnet `6443` path).
- Add the missing token-login step: `sudo k3s kubectl create token headlamp
  --namespace admin`, pasted into Headlamp's login screen, with a note on
  its default ~1-hour lifetime and that regenerating it (not issuing a
  static long-lived credential) is the intended renewal path.
- Expand 5.3 Verification into one consolidated, end-to-end checkup the
  operator runs after **both** K3s setup (401) and administration (501)
  are complete — concrete, testable steps, both browser- and
  command-based, each with a stated expected result — covering: the
  default binding is actually absent, an `auth can-i` read/no-write proof
  for the `headlamp` ServiceAccount, the systemd port-forward and
  `tailscale serve` mapping are active, the browser login itself succeeds,
  and — new — a cross-reference back to 401 §4.3's cluster-level checks
  (node Ready, system pods Running, DNS, ingress, datastore, secrets
  encryption) plus, for the checks that have a Headlamp equivalent, the
  matching visual confirmation in the Headlamp UI itself (Nodes,
  Workloads/Pods, and Namespaces views), so the operator cross-validates
  that Headlamp is accurately reflecting real cluster state, not just that
  it's reachable.
- Produce, in this change's `tasks.md`, the final combined `helm install`
  command showing `sudo -H`, `--kubeconfig` (from the sibling
  `document-helm-cli-install` change), and `--set
  clusterRoleBinding.create=false` (from this change) together, so the two
  changes converge on one coherent command regardless of apply order.

## Capabilities

### New Capabilities

- `headlamp-scoped-access`: Headlamp is deployed with only the
  intentionally-scoped, read-only cluster RBAC this platform grants it (no
  default cluster-admin binding), its manifest is actually applied, its
  access paths (API-server-direct vs. UI-via-Tailscale) are documented
  distinctly, an operator has a documented way to log in, and the whole
  platform — K3s setup and administration together — has one consolidated,
  verifiable checkup procedure spanning both CLI commands and equivalent
  Headlamp UI views.

### Modified Capabilities

(none — no existing `openspec/specs/` capability governs Headlamp's RBAC or
access-verification behavior; `helm-cli-bootstrap`, from the sibling
`document-helm-cli-install` change, governs only installing/pinning the
Helm CLI and is a stated dependency here, not something this change
modifies)

## Impact

- **Documentation**: `docs/501-administration.md` section 5.2 (helm install
  flags, RBAC YAML + apply command + corrected prose), the "Publishing
  Headlamp over Tailscale" subsection (access-path clarification note,
  token-login step), and 5.3 Verification (expanded into a combined
  K3s+administration, CLI+UI checkup). `docs/401-k3s-setup.md` §4.3 gains a
  forward cross-reference noting its checks are the first half of that same
  combined checkup.
- **Host/cluster state**: once applied by an operator, the chart's default
  `ClusterRoleBinding` is not created (or, for an already-deployed host,
  must be explicitly removed — see design.md's Migration Plan), and the
  `headlamp-scoped` `ClusterRole`/`ClusterRoleBinding` becomes the sole
  binding for the `headlamp` ServiceAccount.
- **Dependency**: this change assumes `document-helm-cli-install`'s
  `sudo -H`/`--kubeconfig` fix either lands first or is reconciled at the
  same time — see design.md.
- **Out of scope**: installing the Helm CLI itself (covered by
  `document-helm-cli-install`); per-namespace edit-level RBAC for
  onboarded portfolio projects (covered by
  [701-workload-handoff.md](../../../docs/701-workload-handoff.md), already
  referenced from 5.2 and unchanged here); any change to what Headlamp
  chart version or image is deployed.
