# Private Cluster Administration

Reviewed: 2026-07-30

This phase adds least-privilege administration for the cluster from
[Single-node K3s setup](401-k3s-setup.md): kubectl and k9s from an authorized
operator device, and a permanent Headlamp web UI reachable only over
Tailscale. See [Architecture and responsibilities](101-architecture.md) for how
this fits the trust boundary. All installation commands are run by a human
operator; no repository script performs any of this.

## 5.1 Headlamp exposure decision

**Requirement**: Headlamp must run continuously with a `ClusterIP` Service
(never a public NodePort or Cloudflare ingress) and be reachable only by
authorized tailnet clients.

Candidate exposure mechanisms, evaluated against "least additional
privileged components":

1. **A tailnet-only proxy terminating on the VPS itself**, using
   `tailscale serve` to publish a `kubectl port-forward` (or `kubectl
   proxy`) target running as a systemd unit on the host. Adds no Kubernetes
   controller or extra credentials beyond the Tailscale node already
   installed in [Hardening, part 1](301-hardening-bootstrap.md); the Service
   stays `ClusterIP`.
2. **A node-local endpoint** (e.g., a `hostPort` bound to `127.0.0.1`)
   protected by the host firewall and Tailscale policy. Rejected here
   because it requires the pod to bind a host port, which conflicts with
   keeping the Service `ClusterIP`-only as the spec requires.
3. **The Tailscale Kubernetes operator**, which runs an in-cluster
   controller with its own OAuth client credentials and can expose a
   Service directly on the tailnet. Rejected for this phase: it adds a
   privileged controller and a second Tailscale credential (an OAuth
   client secret) for a single, low-traffic admin UI, which is more
   operational surface than option 1 for the same outcome.

**Decision**: use option 1 — `tailscale serve` on the host, proxying to the
Headlamp `ClusterIP` Service through a persistent `kubectl port-forward`
systemd unit. This keeps Headlamp's Service `ClusterIP`, avoids any new
Kubernetes controller or credential, and reuses the Tailscale node identity
already established for SSH and API access.

## Installing the Helm CLI

K3s installs `kubectl` functionality via its own bundled binary (invoked as
`k3s kubectl`), but does not install Helm — Helm is a separate client tool
this platform needs before 5.2 can run. Install it from Helm's official APT
repository, pinned to an explicit version (update the placeholder after
checking the [Helm install documentation](https://helm.sh/docs/intro/install/)
for the current release at implementation time):

```bash
sudo apt-get install curl gpg apt-transport-https --yes

HELM_BUILDKITE_APT_KEY_ID="DDF78C3E6EBB2D2CC223C95C62BA89D07698DBC6"
curl -fsSL https://packages.buildkite.com/helm-linux/helm-debian/gpgkey > "${TMPDIR:-/tmp}/helm.gpg"

# Verify the key fingerprint before trusting it — abort rather than
# proceed if it doesn't match, since this key is trusted to install
# root-privileged software.
if [ "$(gpg --show-keys --with-colons "${TMPDIR:-/tmp}/helm.gpg" | awk -F: '$1 == "fpr" {print $10}' | head -n 1)" != "${HELM_BUILDKITE_APT_KEY_ID}" ]; then
  echo "ERROR: unexpected Helm APT key ID — potential key compromise" >&2
  exit 1
fi

cat "${TMPDIR:-/tmp}/helm.gpg" | gpg --dearmor | sudo tee /usr/share/keyrings/helm.gpg > /dev/null
echo "deb [signed-by=/usr/share/keyrings/helm.gpg] https://packages.buildkite.com/helm-linux/helm-debian/any/ any main" |
  sudo tee /etc/apt/sources.list.d/helm-stable-debian.list
sudo apt-get update

apt-cache madison helm   # find the exact version string to pin
sudo apt-get install helm="<HELM_CLI_VERSION>"
```

Verify the installed version matches what was pinned:

```bash
helm version --short
```

**Keeping Helm current**: Helm's APT repository is a third-party source
outside `unattended-upgrades`' `-security`-only scope
([601-maintenance.md](601-maintenance.md#61-ubuntu-unattended-security-updates)),
so it never auto-updates. Check for and apply a new version the same way it
was installed — deliberately, not automatically:

```bash
apt-cache madison helm
sudo apt-get install helm="<new version>"
```

## 5.2 Headlamp deployment

Install Headlamp with the official Helm chart, pinned to an explicit chart
and app version (update the version placeholders after checking the
[Headlamp Helm chart](https://headlamp.dev/docs/latest/installation/#helm)
for the current release at implementation time):

```bash
sudo k3s kubectl create namespace admin

sudo -H helm repo add headlamp https://kubernetes-sigs.github.io/headlamp/
sudo -H helm repo update

sudo -H helm --kubeconfig /etc/rancher/k3s/k3s.yaml install headlamp headlamp/headlamp \
  --namespace admin \
  --version "<HEADLAMP_CHART_VERSION>" \
  --set image.tag="<HEADLAMP_APP_VERSION>" \
  --set service.type=ClusterIP \
  --set serviceAccount.create=true \
  --set serviceAccount.name=headlamp \
  --set clusterRoleBinding.create=false
```

`sudo -H` resets `$HOME` to root's home so Helm can read/write its local
repo cache — bare `sudo` leaves `$HOME` pointing at the operator's own
(`700`, operator-owned) home directory, which root can't write into, and
`helm repo add`/`repo update`/`install` all fail as a result. `--kubeconfig`
is needed only on `install`, since `repo add`/`repo update` never talk to
the cluster. `clusterRoleBinding.create=false` disables the chart's own
default `ClusterRoleBinding` (bound to `cluster-admin`) so the scoped RBAC
applied next is the *only* binding Headlamp's ServiceAccount has, not an
addition on top of cluster-admin.

Apply a dedicated `ClusterRole`/`ClusterRoleBinding` scoped to only the
resources this platform's administration workflows need — cluster-wide
**read-only** access to view nodes/pods/events/workloads across namespaces,
plus read-only access to the Flux `GitRepository`/`Kustomization` custom
resources from [Flux GitOps platform](402-flux-gitops.md), already
installed by this point in the run order, so Headlamp can show project
reconciliation status alongside the workloads it reconciles. This is not
edit access: broader, edit-level permissions are granted separately,
per-namespace, only as each portfolio project is onboarded (see [Flux
GitOps platform §7–§9](402-flux-gitops.md#7-project-onboarding-input)),
never by this manifest:

```bash
sudo k3s kubectl apply -f - <<'EOF'
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: headlamp-scoped
rules:
  - apiGroups: [""]
    resources: ["nodes", "pods", "events", "namespaces", "services"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["apps", "batch"]
    resources: ["deployments", "statefulsets", "daemonsets", "jobs", "cronjobs"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["source.toolkit.fluxcd.io"]
    resources: ["gitrepositories"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["kustomize.toolkit.fluxcd.io"]
    resources: ["kustomizations"]
    verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: headlamp-scoped-binding
subjects:
  - kind: ServiceAccount
    name: headlamp
    namespace: admin
roleRef:
  kind: ClusterRole
  name: headlamp-scoped
  apiGroup: rbac.authorization.k8s.io
EOF
```

Grant broader edit permissions per-namespace only as each portfolio project
is onboarded, following the checklist in [Portfolio workload
handoff](701-workload-handoff.md) — this is a separate, later step, not
part of the manifest above.

**Already deployed Headlamp before this fix?** The chart's default
`cluster-admin`-bound `ClusterRoleBinding` won't disappear on its own —
find and remove it explicitly, then re-verify only the scoped binding
remains:

```bash
sudo k3s kubectl get clusterrolebinding | grep headlamp
sudo k3s kubectl delete clusterrolebinding <STALE_BINDING_NAME>   # the one that is not headlamp-scoped-binding
sudo k3s kubectl get clusterrolebinding | grep headlamp   # expect only headlamp-scoped-binding now
```

Confirm the Service is `ClusterIP`:

```bash
sudo k3s kubectl get svc -n admin headlamp
```

## Publishing Headlamp over Tailscale

On the VPS host, run a persistent port-forward as a systemd unit
(`/etc/systemd/system/headlamp-port-forward.service`):

```ini
[Unit]
Description=Port-forward Headlamp ClusterIP to localhost
After=k3s.service
Requires=k3s.service

[Service]
ExecStart=/usr/local/bin/k3s kubectl port-forward -n admin svc/headlamp 8080:80 --address=127.0.0.1
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now headlamp-port-forward.service
```

Then publish that local port on the tailnet using Tailscale Serve (requires
[HTTPS certificates](https://tailscale.com/kb/1153/enabling-https) enabled
for the tailnet):

```bash
sudo tailscale serve --bg --https=443 http://127.0.0.1:8080
```

This creates no public listener: `tailscale serve` binds only to the
tailnet interface, matching the directional ACL grant from [Hardening, part
1: Tailscale installation and access
policy](301-hardening-bootstrap.md#2-tailscale-installation-and-access-policy)
which already permits `tag:operator` to reach the VPS on the Headlamp port.

**Two independent access paths, both over the same tailnet grant**:
kubectl/k9s ([5.4](#54-kubectl-and-k9s)) connect directly to the Kubernetes
API server on `6443`. A browser reaches Headlamp's UI on `443` via
`tailscale serve`, set up above. These never overlap: Headlamp's own pod
talks to the API server in-cluster, through its `ClusterIP` Service and its
own ServiceAccount token — never through the tailnet's `6443` path at all.
A client using one path never touches the other.

### Logging into Headlamp

Generate a login token for the `headlamp` ServiceAccount and use it at the
published tailnet URL:

```bash
sudo k3s kubectl create token headlamp --namespace admin
```

Paste the printed token into Headlamp's login screen at
`https://<VPS_TAILSCALE_MAGICDNS_NAME>/`. The token is short-lived (~1 hour
by default) — when it expires, re-run this command and log in again. Do not
replace it with a static, non-expiring credential; regenerating on expiry
is the intended renewal path.

## 5.3 Verification

This is the combined checkup for both [K3s setup](401-k3s-setup.md#43-verification)
and this administration layer — run it after completing 5.1 through
"Publishing Headlamp over Tailscale" and the login step above. It's one
pass covering everything, not two separate checkups to remember.

**K3s layer** (from [401-k3s-setup.md
§4.3](401-k3s-setup.md#43-verification) — already covered if you completed
that section; re-run it here only if you skipped straight to
administration): node `Ready`, system pods `Running`, DNS resolves,
ingress service bound, embedded SQLite datastore, secrets encryption
enabled.

**RBAC** — confirm the default `cluster-admin` binding is gone and only the
scoped one remains:

```bash
sudo k3s kubectl get clusterrolebinding | grep headlamp
```

Expect exactly one line, referencing `headlamp-scoped-binding` — no binding
to `cluster-admin`.

Confirm the `headlamp` ServiceAccount can read but cannot write:

```bash
sudo k3s kubectl auth can-i list pods --as=system:serviceaccount:admin:headlamp -A
sudo k3s kubectl auth can-i delete deployments --as=system:serviceaccount:admin:headlamp -A
```

Expect `yes`, then `no`.

**Access-path liveness**:

```bash
sudo systemctl status headlamp-port-forward.service
sudo tailscale serve status
```

Expect `active (running)`, and the `443 -> 127.0.0.1:8080` mapping listed.

**Login** — from an authorized tailnet client, visit
`https://<VPS_TAILSCALE_MAGICDNS_NAME>/`; expect Headlamp's token-login
prompt. Paste the token from "Logging into Headlamp" above; expect a
successful login showing the cluster overview. Try deleting a resource
from the UI — expect it to be rejected, consistent with the read-only
`auth can-i` result above.

**Headlamp UI parity** — for each K3s-layer check above that has a visual
equivalent, confirm Headlamp shows the same thing `kubectl` does (this is a
trust check on Headlamp itself, not a new fact about the cluster):

| CLI check (401 §4.3) | Headlamp UI view | Expect |
| --- | --- | --- |
| `sudo k3s kubectl get nodes -o wide` | Nodes | Same single node, `Ready` |
| `sudo k3s kubectl get pods --all-namespaces` | Workloads / Pods | CoreDNS, local-path-provisioner, metrics-server, Traefik all `Running`/`Ready` |
| `sudo k3s kubectl get namespaces` | Namespaces | `kube-system`, `admin`, `edge` (and any provisioned `project-*` namespaces) listed |

**Positive** — from an authorized tailnet client (`tag:operator`):

```bash
curl -sSI https://<VPS_TAILSCALE_MAGICDNS_NAME>/
```

Expect `HTTP/2 200` and the Headlamp UI to load in a browser at that
address, without traversing Cloudflare or the public application ingress.

**Negative** — from the public Internet (a network without the tailnet
client installed):

```bash
curl -sSI --max-time 5 https://<LINODE_PUBLIC_IP>:443/ 2>&1 | head -5
nc -zv -w5 <LINODE_PUBLIC_IP> 8080
```

Expect both to fail (connection refused or timeout): there is no Cloudflare
DNS record, no provider firewall rule, and no host firewall rule exposing
Headlamp publicly — `tailscale serve` traffic never reaches the host's
public interface at all.

## 5.4 kubectl and k9s

Install both on the operator's own device (not the VPS) and point them at
the kubeconfig retrieved in [Single-node K3s
setup](401-k3s-setup.md#45-kubeconfig-and-token-handling):

```bash
export KUBECONFIG=~/.kube/vps-k3s.yaml
kubectl get nodes
k9s
```

Both connect to the API over Tailscale (the kubeconfig's `server:` field
uses the Tailscale address), so they work from any authorized operator
device without additional exposure. Keep `~/.kube/vps-k3s.yaml` at mode
`0600` and out of any synced or shared directory.

## 5.5 Recovery when Headlamp is unavailable

Headlamp (and its port-forward/serve path) is a convenience layer, not a
dependency for cluster recovery. If it is unreachable:

1. **kubectl/k9s** (5.4) work independently of Headlamp — use them for any
   inspection or remediation Headlamp would otherwise provide.
2. **SSH over Tailscale** (established in [Hardening, part
   1](301-hardening-bootstrap.md)) reaches the host directly.
3. **systemd** on the host diagnoses the failure directly:

   ```bash
   sudo systemctl status headlamp-port-forward.service
   sudo journalctl -u headlamp-port-forward.service -n 100 --no-pager
   sudo tailscale serve status
   sudo k3s kubectl get pods -n admin
   sudo k3s kubectl logs -n admin deploy/headlamp
   ```

4. **Provider console** (Lish/Glish, verified in [Linode
   foundation](201-linode-foundation.md#1-linode-prerequisites)) remains the
   final fallback if Tailscale itself is degraded.

Restart the affected component (`systemctl restart
headlamp-port-forward.service`; `sudo -H helm --kubeconfig
/etc/rancher/k3s/k3s.yaml upgrade`/`sudo k3s kubectl rollout restart` for
the Headlamp Deployment; or `tailscale serve --bg --https=443
http://127.0.0.1:8080` to re-apply the serve config) once the root cause is
identified.

## 5.6 Flux administration

The Flux CLI is installed in [Flux GitOps platform
§1](402-flux-gitops.md#1-installing-the-flux-cli), not here — `402` runs
before this administration phase in the operator's run order and needs the
CLI for its own installation and verification steps. This section covers
the ongoing administration tasks an operator returns to after a project is
already onboarded.

**Health inspection**:

```bash
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml check
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml get sources git -A
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml get kustomizations -A
```

Expect every controller `Ready` (`flux check`) and every project's
`GitRepository`/`Kustomization` `Ready` with a recent `Last reconciled`
time. A `Kustomization` stuck `False`/`Unknown` is the first sign of a
project-side problem (a bad manifest, a missing image, an RBAC gap) —
inspect its status for the specific failure:

```bash
sudo kubectl describe kustomization <name> -n <PROJECT_NAMESPACE>
```

**Manual reconciliation** — force an immediate check instead of waiting for
the next scheduled `interval`, useful when troubleshooting a change that
should already have landed:

```bash
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml reconcile source git <name> -n <PROJECT_NAMESPACE>
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml reconcile kustomization <name> -n <PROJECT_NAMESPACE> --with-source
```

**Suspend/resume** — stop a project's reconciliation temporarily (for
example, while an operator manually inspects or corrects namespace state)
without deleting its `GitRepository`/`Kustomization`:

```bash
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml suspend kustomization <name> -n <PROJECT_NAMESPACE>
# ... manual inspection/correction ...
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml resume kustomization <name> -n <PROJECT_NAMESPACE>
```

A suspended `Kustomization` does not prune or reconcile until resumed —
confirm intended state with
`sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml get kustomizations -n <PROJECT_NAMESPACE>`
(status column shows `Suspended`).

**Controller upgrade and recovery**: see [Flux GitOps platform §4 (upgrade
and rollback)](402-flux-gitops.md#4-flux-upgrade-and-rollback) and [§5
(removal and recovery)](402-flux-gitops.md#5-flux-removal-and-recovery) —
both remain administration-phase procedures, run the same way whether this
is the first installation or a later maintenance pass.

**If Flux itself is unreachable or its controllers are crash-looping**,
`kubectl`/k9s (5.4) and Headlamp's read-only Flux resource view (5.2) work
independently of Flux's own health — use them to inspect controller pod
status and logs (`sudo kubectl logs -n flux-system deploy/source-controller`,
`deploy/kustomize-controller`) the same way 5.5 diagnoses Headlamp.
