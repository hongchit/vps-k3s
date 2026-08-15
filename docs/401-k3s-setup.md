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
edge](302-cloudflare-edge.md#1-cloudflare-dns-and-origin-ca) as a single,
platform-owned Kubernetes Secret, and expose it to every project through
Traefik's `TLSStore` named `default` — Traefik applies the `default`
TLSStore's certificate across entrypoints regardless of which namespace the
`TLSStore` object itself is defined in, so this is the only place the
private key needs to exist. Run the Secret creation directly on the host so
the private key never touches a file tracked by Git or a shell history
entry with an unmasked path:

```bash
sudo k3s kubectl create namespace edge
sudo k3s kubectl create secret tls cloudflare-origin-cert \
  --namespace edge \
  --cert=/path/outside/repo/origin.pem \
  --key=/path/outside/repo/origin-key.pem
```

**Before relying on the `default` TLSStore, verify the installed K3s-bundled
Traefik version actually resolves it across namespaces** — this is a
Traefik behavior this documentation depends on, not a Kubernetes-API
guarantee, so confirm it against the specific version in place rather than
assuming it:

```bash
sudo k3s kubectl apply -f - <<'EOF'
apiVersion: traefik.io/v1alpha1
kind: TLSStore
metadata:
  name: default
  namespace: edge
spec:
  defaultCertificate:
    secretName: cloudflare-origin-cert
EOF
```

Then exercise [Portfolio workload handoff §7.7's platform readiness smoke
test](701-workload-handoff.md#77-platform-readiness-smoke-test), which
deploys a throwaway `Ingress` requesting TLS with **no** `tls.secretName`
of its own — if the smoke test's `curl` succeeds over HTTPS, the `default`
TLSStore resolved correctly and every project's `Ingress` can omit
`tls.secretName` the same way. Record the Traefik version checked and the
result here once verified for this deployment.

**If verification fails** (the smoke test's `Ingress` cannot resolve TLS
without its own Secret), fall back to a namespace-local copy of the same
certificate/key material instead — created by the operator, never
committed to Git, and never created by a project's own `flux-deployer`
ServiceAccount:

```bash
sudo k3s kubectl create secret tls cloudflare-origin-cert \
  --namespace project-<PROJECT_NAME> \
  --cert=/path/outside/repo/origin.pem \
  --key=/path/outside/repo/origin-key.pem
```

A project's `Ingress` then sets `tls.secretName: cloudflare-origin-cert`
explicitly (resolved within its own namespace) instead of relying on the
platform default. Record this fallback as a deliberate, dated decision
rather than silently reverting to it — see [Flux GitOps platform
§10](402-flux-gitops.md#10-deployment-target-descriptor) for how a
project's deployment-target descriptor records which TLS mode applies to
it. Either way, the certificate and private key are never regenerated for
this step — both paths reuse the single certificate/key pair from
[Cloudflare edge §1](302-cloudflare-edge.md#1-cloudflare-dns-and-origin-ca).

## 4.4 Bounded multi-project tenancy foundations

These are public-safe, placeholder-named examples showing the *shape* of
what a project namespace receives — not a deployment this repository
performs, and not the procedure an operator runs by hand. K3s's default
networking is **not** a hostile multi-tenant boundary; namespaces and RBAC
here provide organizational containment among trusted, self-owned portfolio
projects, not isolation from an untrusted tenant.

```yaml
# rendered by scripts/render-project-onboarding.sh — see 402 §8
apiVersion: v1
kind: Namespace
metadata:
  name: project-<PROJECT_NAME>
---
apiVersion: v1
kind: ServiceAccount
metadata:
  name: flux-deployer
  namespace: project-<PROJECT_NAME>
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: flux-deployer
  namespace: project-<PROJECT_NAME>
rules:
  - apiGroups: ["apps"]
    resources: ["deployments"]
    verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
  - apiGroups: ["networking.k8s.io"]
    resources: ["ingresses"]
    verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
  - apiGroups: [""]
    resources: ["services"]
    verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
  - apiGroups: ["apps"]
    resources: ["replicasets"]
    verbs: ["get", "list", "watch"]
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: flux-deployer-binding
  namespace: project-<PROJECT_NAME>
subjects:
  - kind: ServiceAccount
    name: flux-deployer
    namespace: project-<PROJECT_NAME>
roleRef:
  kind: Role
  name: flux-deployer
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

This is a deliberately narrower `Role` than an earlier version of this
document used (`resources: ["*"]`, `verbs: ["*"]`): `flux-deployer` is
scoped to exactly the workload kinds Flux reconciliation needs
(Deployments, Services, Ingresses, plus read-only ReplicaSets/Pods) and
grants nothing on Secrets, RBAC objects, Nodes, Namespaces, or another
project's namespace. The quota values above are conservative starting
points for a 4 GB host running multiple projects simultaneously; a project
needing more must justify it against the checkpoints in [Portfolio
workload handoff](701-workload-handoff.md#75-resize-checkpoints).

**The operator does not hand-edit or hand-apply this YAML.** It is
generated, reviewed, and applied through the project onboarding procedure
in [Flux GitOps platform §7–§9](402-flux-gitops.md#7-project-onboarding-input)
— including the accompanying `GitRepository`/`Kustomization` resources
this section doesn't show, since a project's Flux tenancy is more than
just namespace/RBAC/quota. Once that procedure's own verification passes
(namespace `Active`, all objects present, RBAC boundary confirmed in both
directions), continue to [Flux GitOps platform
§10](402-flux-gitops.md#10-deployment-target-descriptor) for the
descriptor handed to the project, and to [Portfolio workload handoff
§7.6](701-workload-handoff.md#76-deploying-a-workload-into-a-provisioned-namespace)
for how the project itself then deploys into it.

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
