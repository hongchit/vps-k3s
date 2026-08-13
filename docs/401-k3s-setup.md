# Single-Node K3s Setup

Reviewed: 2026-07-30

This phase installs one K3s server on the hardened host from [Hardening,
part 1](301-hardening-bootstrap.md) (and, for the AppArmor/logging/updates
baseline, [Hardening, part 2](303-hardening-baseline.md)). The architecture
is one Ubuntu 26.04 LTS node running the K3s control plane, agent, and
embedded SQLite datastore — intended for disposable portfolio
demonstrations, not high availability. See [Architecture and
responsibilities](101-architecture.md) for how this layer relates to
administration ([Private cluster
administration](501-administration.md)), upgrades ([Automated
maintenance](601-maintenance.md)), and workloads ([Portfolio workload
handoff](701-workload-handoff.md)).

All installation commands are run by a human operator over SSH (via
Tailscale); no repository script performs any of this.

## 4.1 Selecting the initial K3s release

Choose an explicit K3s version from the [release
list](https://github.com/k3s-io/k3s/releases) rather than an unpinned
"latest" install. Prefer the most recent version on the **stable** channel
at review time, since [Automated maintenance](601-maintenance.md) later
configures the system-upgrade-controller to track that same channel — using
stable for both the initial install and subsequent upgrades avoids an
immediate version-skew jump.

Record the selected version here once chosen for this deployment:
`INSTALL_K3S_VERSION="<K3S_VERSION>"` (placeholder — do not commit a real
production version tied to a live host if that would identify the
deployment; a generic example version is fine for documentation purposes).

## 4.2 Installation

1. Create `/etc/rancher/k3s/config.yaml` **before** running the installer,
   so the first start already has the required configuration:

   ```yaml
   # /etc/rancher/k3s/config.yaml
   write-kubeconfig-mode: "0600"
   tls-san:
     - "<VPS_TAILSCALE_IP_OR_MAGICDNS_NAME>"
   secrets-encryption: true
   node-external-ip: "<LINODE_PUBLIC_IP>"
   ```

   - `secrets-encryption: true` must be set **before first start** — it
     cannot be enabled retroactively without a separate re-key procedure.
   - `tls-san` should list the Tailscale address the operator will use to
     reach the API, since the API is never reached over the public IP.
   - No `datastore-endpoint` is set: this uses the default embedded SQLite
     datastore, matching the single-node, non-HA design.
   - CNI, network-policy controller, and Traefik are left at their K3s
     defaults (no `--flannel-backend`, `--disable-network-policy`, or
     `--disable=traefik` overrides), per the design decision to minimize
     memory and maintenance on a 4 GB host.

2. Run the pinned installer:

   ```bash
   curl -sfL https://get.k3s.io |
     INSTALL_K3S_VERSION="<K3S_VERSION>" \
     sh -s - server
   ```

3. K3s installs and starts as the `k3s` systemd service, binding the
   Kubernetes API to all interfaces on TCP 6443. Public reachability is
   prevented by the host firewall from [Hardening, part
   1](301-hardening-bootstrap.md#4-host-firewall), which allows 6443 only on
   `tailscale0`, and by the Linode Cloud Firewall from [Linode
   foundation](201-linode-foundation.md#2-default-deny-linode-cloud-firewall),
   which never opens 6443 at all.

## 4.3 Verification

```bash
sudo systemctl status k3s
sudo k3s kubectl get nodes -o wide
sudo k3s kubectl get pods --all-namespaces
sudo k3s kubectl cluster-info
sudo k3s kubectl get componentstatuses 2>/dev/null || true   # informational only; deprecated API
```

Confirm:

- **Node**: exactly one node, `STATUS: Ready`.
- **System pods**: CoreDNS, the local-path-provisioner, metrics-server, and
  Traefik (in `kube-system`) all report `Running`/`Ready`.
- **DNS**: `sudo k3s kubectl run -it --rm dns-test --image=busybox --restart=Never -- nslookup kubernetes.default` resolves successfully.
- **Ingress**: `sudo k3s kubectl get svc -n kube-system traefik` shows a
  `LoadBalancer`/`ClusterIP` service bound to the node.
- **Datastore**: `sudo k3s kubectl get --raw /db/info 2>/dev/null || sudo systemctl status k3s | grep -i sqlite` confirms embedded SQLite (no external datastore configured).
- **Reboot persistence**:

  ```bash
  sudo reboot
  # after reconnecting over Tailscale:
  sudo systemctl status k3s
  sudo k3s kubectl get nodes
  ```

- **API exposure**: repeat the negative checks from [Cloudflare
  edge](302-cloudflare-edge.md#3-verifying-the-edge-boundary) — TCP
  6443 must not be reachable from outside the tailnet.
- **Secret encryption**:

  ```bash
  sudo k3s secrets-encrypt status
  ```

  Confirm the output reports encryption **Enabled** and the encryption
  status is not mid-rotation (`Current Rotation Stage: reencrypt_finished`
  or equivalent completed state on first install).

These checks are the first half of one combined checkup completed in
[Private cluster administration §5.3](501-administration.md#53-verification),
once administration (including Headlamp) is also set up.

## Origin TLS for public ingress

Once the cluster is verified, inject the Cloudflare Origin CA certificate
created in [Cloudflare
edge](302-cloudflare-edge.md#1-cloudflare-dns-and-origin-ca) as a
Kubernetes Secret, typed for Traefik's default TLS store. Run this directly
on the host so the private key never touches a file tracked by Git or a
shell history entry with an unmasked path:

```bash
sudo k3s kubectl create namespace edge
sudo k3s kubectl create secret tls cloudflare-origin-cert \
  --namespace edge \
  --cert=/path/outside/repo/origin.pem \
  --key=/path/outside/repo/origin-key.pem
```

This Secret lives in the `edge` namespace and is not directly usable by a
project's own `Ingress`/`IngressRoute` — a Kubernetes `Ingress`'s TLS
Secret must be in the same namespace as the `Ingress` itself. Each project
namespace creates its own copy of the same cert/key material as a
`cloudflare-origin-cert` Secret, documented with the exact command in
[Portfolio workload handoff
§7.6](701-workload-handoff.md#76-deploying-a-workload-into-a-provisioned-namespace);
this repository does not define application-specific ingress objects.

## 4.4 Bounded multi-project tenancy foundations

These are public-safe, placeholder-named examples a consuming project
adapts — not a deployment this repository performs. K3s's default
networking is **not** a hostile multi-tenant boundary; namespaces and RBAC
here provide organizational containment among trusted, self-owned portfolio
projects, not isolation from an untrusted tenant.

```yaml
# namespace-template.yaml
apiVersion: v1
kind: Namespace
metadata:
  name: project-<PROJECT_NAME>
---
apiVersion: v1
kind: ServiceAccount
metadata:
  name: project-<PROJECT_NAME>-deployer
  namespace: project-<PROJECT_NAME>
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: project-<PROJECT_NAME>-editor
  namespace: project-<PROJECT_NAME>
rules:
  - apiGroups: ["", "apps", "batch", "networking.k8s.io"]
    resources: ["*"]
    verbs: ["*"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: project-<PROJECT_NAME>-editor-binding
  namespace: project-<PROJECT_NAME>
subjects:
  - kind: ServiceAccount
    name: project-<PROJECT_NAME>-deployer
    namespace: project-<PROJECT_NAME>
roleRef:
  kind: Role
  name: project-<PROJECT_NAME>-editor
  apiGroup: rbac.authorization.k8s.io
---
apiVersion: v1
kind: LimitRange
metadata:
  name: default-bounds
  namespace: project-<PROJECT_NAME>
spec:
  limits:
    - type: Container
      default:
        cpu: "500m"
        memory: "512Mi"
      defaultRequest:
        cpu: "100m"
        memory: "128Mi"
---
apiVersion: v1
kind: ResourceQuota
metadata:
  name: default-quota
  namespace: project-<PROJECT_NAME>
spec:
  hard:
    requests.cpu: "1"
    requests.memory: "1Gi"
    limits.cpu: "2"
    limits.memory: "2Gi"
    pods: "10"
```

The quota values above are conservative starting points for a 4 GB host
running multiple projects simultaneously; a project needing more must
justify it against the checkpoints in [Portfolio workload
handoff](701-workload-handoff.md#75-resize-checkpoints).

Substitute `<PROJECT_NAME>` consistently across all six references above
(the `Namespace`, and the `namespace:` field on the `ServiceAccount`,
`Role`, `RoleBinding`, `LimitRange`, and `ResourceQuota`) before applying:

```bash
sudo k3s kubectl apply -f namespace-template.yaml
```

Verify every object was created:

```bash
sudo k3s kubectl get namespace project-<PROJECT_NAME>
sudo k3s kubectl get sa,role,rolebinding,limitrange,resourcequota -n project-<PROJECT_NAME>
```

Expect the namespace `Active`, and all five other objects present.

Confirm the RBAC boundary holds in both directions — the project's deployer
can act within its own namespace, and nowhere else:

```bash
sudo k3s kubectl auth can-i '*' '*' --as=system:serviceaccount:project-<PROJECT_NAME>:project-<PROJECT_NAME>-deployer -n project-<PROJECT_NAME>
# expect: yes

sudo k3s kubectl auth can-i '*' '*' --as=system:serviceaccount:project-<PROJECT_NAME>:project-<PROJECT_NAME>-deployer -n admin
# expect: no
```

Once the namespace foundation is verified, continue to [Portfolio workload
handoff §7.6](701-workload-handoff.md#76-deploying-a-workload-into-a-provisioned-namespace)
to deploy a workload into it.

## 4.5 Kubeconfig and token handling

- K3s writes the admin kubeconfig to `/etc/rancher/k3s/k3s.yaml` with mode
  `0600` (enforced by `write-kubeconfig-mode` in [4.2](#42-installation)).
- Retrieve it for local `kubectl`/k9s use (see [Private cluster
  administration](501-administration.md#54-kubectl-and-k9s)) over Tailscale
  only:

  ```bash
  scp <OPERATOR_USER>@<VPS_TAILSCALE_ADDR>:/etc/rancher/k3s/k3s.yaml ~/.kube/vps-k3s.yaml
  chmod 600 ~/.kube/vps-k3s.yaml
  ```

  Edit the copied file's `server:` field to use the Tailscale address if it
  does not already match the `tls-san` entry from [4.2](#42-installation).
- The **node token** at `/var/lib/rancher/k3s/server/node-token` is needed
  only if a second server/agent node is ever added — out of scope for this
  single-node design — but is protected with root-only permissions by
  default. Do not copy it off the host.
- Neither the kubeconfig, the node token, nor
  `/var/lib/rancher/k3s/server/cred` (encryption key material) is ever
  copied into this repository, matching [Secrets and private
  information](secrets.md) and the `.gitignore` patterns validated by
  `scripts/validate.sh`.

## 4.6 Service inspection, recreation, and limitations

**Inspection**:

```bash
sudo systemctl status k3s
sudo journalctl -u k3s -n 200 --no-pager
sudo k3s kubectl get events --all-namespaces --sort-by=.lastTimestamp
```

**Uninstall and recreation** (the K3s installer places an uninstall script
on the host):

```bash
sudo /usr/local/bin/k3s-uninstall.sh
```

Recreation follows [4.1](#41-selecting-the-initial-k3s-release) through
[4.5](#45-kubeconfig-and-token-handling) again from a clean host, or from a
freshly rebuilt Linode per the migration guidance starting at [Linode
foundation](201-linode-foundation.md). Because configuration is captured in
this documentation and `/etc/rancher/k3s/config.yaml`, the **cluster** is
deterministically reconstructable.

**Limitations — explicitly not claimed**: this platform uses a single node
with an embedded, unbacked SQLite datastore. There is no etcd, no external
datastore, no automated snapshotting, and no off-site backup in this phase.
**Recreating the cluster does not recover workload data** (persistent
volumes, PostgreSQL contents, or anything else state-bearing) — see
[Portfolio workload handoff](701-workload-handoff.md#initial-platform-assumes-disposable-workload-state)
for the explicit disposable-state boundary. If durable recovery is ever
required, it is a distinct future proposal (external datastore, backup
tooling, or object storage), not an assumption of this platform.
