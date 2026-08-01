## ADDED Requirements

### Requirement: Chart's default cluster-admin binding is never created
The documented `helm install headlamp ...` command SHALL include `--set
clusterRoleBinding.create=false`, so the Headlamp chart's default
`cluster-admin`-bound `ClusterRoleBinding` is never created on a new
deployment.

#### Scenario: Fresh deployment has no default binding
- **WHEN** an operator runs the documented `helm install` command on a
  namespace where Headlamp has never been deployed
- **THEN** `sudo k3s kubectl get clusterrolebinding` shows no binding to
  the `cluster-admin` `ClusterRole` for the `headlamp` ServiceAccount

### Requirement: Scoped RBAC manifest is actually applied
`docs/501-administration.md` SHALL show the exact command that applies the
`headlamp-scoped` `ClusterRole`/`ClusterRoleBinding` manifest, immediately
alongside the manifest itself, so the manifest is not left as a
copy-nowhere code block.

#### Scenario: Operator applies the scoped RBAC as documented
- **WHEN** an operator follows the documented apply command for the
  `headlamp-scoped` manifest
- **THEN** `sudo k3s kubectl get clusterrolebinding headlamp-scoped-binding`
  and `sudo k3s kubectl get clusterrole headlamp-scoped` both succeed and
  show the expected rules

### Requirement: Scoped RBAC becomes the only binding for Headlamp
After following section 5.2 in order (disabling the default binding, then
applying the scoped manifest), the `headlamp` ServiceAccount SHALL have
exactly one `ClusterRoleBinding`: `headlamp-scoped-binding`.

#### Scenario: Only the scoped binding exists
- **WHEN** an operator lists cluster role bindings after completing section
  5.2 in order
- **THEN** `sudo k3s kubectl get clusterrolebinding | grep headlamp` shows
  exactly one line, referencing `headlamp-scoped-binding`, and no binding
  to `cluster-admin`

### Requirement: RBAC prose matches the manifest it describes
The prose describing the `headlamp-scoped` manifest SHALL NOT claim access
levels (such as namespace-scoped edit access) the shown manifest does not
grant. Any broader access (e.g. edit access in specific namespaces) SHALL
be described as a separate, not-yet-applied step, matching what the
manifest actually contains at that point in the document.

#### Scenario: Prose accurately describes a read-only manifest
- **WHEN** a reader compares the prose immediately preceding the
  `headlamp-scoped` YAML block against that YAML's `rules`
- **THEN** every access level the prose describes is present in the
  manifest's `verbs`, and the manifest grants no verb beyond `get`,
  `list`, and `watch`

### Requirement: Kubernetes API and Headlamp UI access paths are documented distinctly
`docs/501-administration.md` SHALL explicitly distinguish, in prose, the
Kubernetes API server path (`6443`, used directly by `kubectl`/`k9s` per
section 5.4) from Headlamp's UI path (`443` via `tailscale serve`), and
state that Headlamp's own connection to the API server is in-cluster, not
via the tailnet `6443` path.

#### Scenario: Reader can identify which path a given tool uses
- **WHEN** an operator reads section 5 end to end
- **THEN** they can correctly state that `k9s`/`kubectl` reach the cluster
  over `6443`, that a browser reaches Headlamp over `443`, and that these
  are independent paths rather than the same connection

### Requirement: Documented token-login step
`docs/501-administration.md` SHALL document the command that generates a
Headlamp login token for the `headlamp` ServiceAccount, and the step of
using it to log into the published Headlamp UI, including its default
lifetime and the expectation that it is regenerated (not replaced by a
static long-lived credential) when it expires.

#### Scenario: Operator logs into Headlamp
- **WHEN** an operator runs the documented `sudo k3s kubectl create token
  headlamp --namespace admin` command and pastes the output into
  Headlamp's login screen at the published tailnet URL
- **THEN** they are logged in and see the cluster overview scoped to the
  `headlamp-scoped` `ClusterRole`'s permissions

#### Scenario: Token expiry is handled by regeneration
- **WHEN** an operator's Headlamp session token expires (default ~1 hour)
- **THEN** the documented recovery is to re-run the token-creation command
  and log in again, not to create a non-expiring token or Secret

### Requirement: Combined command reflects both this change and the Helm CLI install fix
The `helm install headlamp ...` command documented after this change and
the sibling `document-helm-cli-install` change are both applied SHALL
include `sudo -H`, `--kubeconfig /etc/rancher/k3s/k3s.yaml`, and `--set
clusterRoleBinding.create=false` together in one command, regardless of
which change was applied first.

#### Scenario: Command is coherent after both changes are applied
- **WHEN** both this change and `document-helm-cli-install` have been
  applied to `docs/501-administration.md`, in either order
- **THEN** the resulting `helm install headlamp ...` command includes
  `sudo -H`, `--kubeconfig /etc/rancher/k3s/k3s.yaml`, and `--set
  clusterRoleBinding.create=false` simultaneously, with no flag lost from
  either change

### Requirement: Verifiable, testable checkup procedure
Section 5.3 SHALL include a checkup procedure covering, each with a stated
command or browser action and its expected result: absence of the default
`cluster-admin` binding, a read-allowed/write-denied `auth can-i` proof for
the `headlamp` ServiceAccount, the `headlamp-port-forward.service` and
`tailscale serve` mapping both being active, and a successful browser
login using the documented token step.

#### Scenario: Operator runs the full checkup after deployment
- **WHEN** an operator runs every command in the expanded 5.3 checkup in
  order after completing sections 5.1–5.2 and "Publishing Headlamp over
  Tailscale"
- **THEN** each command's actual output matches its documented expected
  result: no `cluster-admin` binding found; `auth can-i list pods` returns
  `yes` and `auth can-i delete deployments` returns `no` for the
  `headlamp` ServiceAccount; both the systemd unit and `tailscale serve`
  show active/running state; and the browser login succeeds

#### Scenario: A checkup step fails
- **WHEN** any single checkup command's actual output does not match its
  documented expected result
- **THEN** the operator can identify, from that specific step alone, which
  part of the setup (RBAC, port-forward, tailscale serve, or token) is
  broken, without needing to re-run the entire deployment

### Requirement: Combined K3s-and-administration checkup
Section 5.3's checkup SHALL serve as one consolidated verification pass an
operator runs after completing both K3s setup ([401-k3s-setup.md
§4.3](../../../docs/401-k3s-setup.md#43-verification)) and administration
(501), cross-referencing 4.3's cluster-level checks rather than duplicating
them, so the operator has a single, complete "is the whole platform
correctly set up" checkpoint instead of two disconnected ones.

#### Scenario: Operator runs one pass covering both layers
- **WHEN** an operator has completed both 401 and 501 and runs the 5.3
  checkup
- **THEN** the checkup confirms both K3s-layer facts (node Ready, system
  pods Running, DNS resolves, ingress bound, embedded SQLite datastore,
  secrets encryption enabled — per 4.3) and administration-layer facts
  (scoped RBAC only, port-forward/tailscale-serve liveness, successful
  browser login), without needing to separately re-run 4.3 from scratch

### Requirement: Headlamp UI visually confirms cluster state
For each checkup fact that has a natural visual counterpart in the
Headlamp UI (node readiness, workload/pod status, namespace list), section
5.3 SHALL include the equivalent browser-based check alongside its CLI
counterpart, so the operator confirms Headlamp accurately reflects real
cluster state rather than only confirming it is reachable.

#### Scenario: Nodes view matches kubectl
- **WHEN** an operator opens Headlamp's Nodes view after confirming node
  readiness via `sudo k3s kubectl get nodes -o wide`
- **THEN** Headlamp shows the same single node with the same Ready status

#### Scenario: Workloads/Pods view matches kubectl
- **WHEN** an operator opens Headlamp's Workloads or Pods view after
  confirming system pod status via `sudo k3s kubectl get pods
  --all-namespaces`
- **THEN** Headlamp shows CoreDNS, the local-path-provisioner,
  metrics-server, and Traefik in the same Running/Ready state

#### Scenario: Namespaces view matches kubectl
- **WHEN** an operator opens Headlamp's Namespaces view
- **THEN** Headlamp lists `kube-system`, `admin`, and `edge` (and any
  provisioned `project-*` namespaces), matching what `sudo k3s kubectl get
  namespaces` reports
