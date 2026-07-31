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

## 5.2 Headlamp deployment

Install Headlamp with the official Helm chart, pinned to an explicit chart
and app version (update the version placeholders after checking the
[Headlamp Helm chart](https://headlamp.dev/docs/latest/installation/#helm)
for the current release at implementation time):

```bash
sudo k3s kubectl create namespace admin

helm repo add headlamp https://kubernetes-sigs.github.io/headlamp/
helm repo update

helm install headlamp headlamp/headlamp \
  --namespace admin \
  --version "<HEADLAMP_CHART_VERSION>" \
  --set image.tag="<HEADLAMP_APP_VERSION>" \
  --set service.type=ClusterIP \
  --set serviceAccount.create=true \
  --set serviceAccount.name=headlamp
```

Scope Headlamp's RBAC to a dedicated `ClusterRole`/`ClusterRoleBinding`
rather than the chart's default cluster-admin-equivalent binding, covering
only the resources this platform's administration workflows need (viewing
nodes/pods/events across namespaces, and edit access within
`project-*`/`admin`/`edge` namespaces):

```yaml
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
```

Grant broader edit permissions per-namespace only as each portfolio project
is onboarded, following the checklist in [Portfolio workload
handoff](701-workload-handoff.md).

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

## 5.3 Verification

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
headlamp-port-forward.service`, `helm upgrade`/`rollout restart` for the
Headlamp Deployment, or `tailscale serve --bg --https=443
http://127.0.0.1:8080` to re-apply the serve config) once the root cause is
identified.
