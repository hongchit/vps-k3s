# Operator Command Cheatsheet

Reviewed: 2026-08-15

A quick-reference index of commands already documented across this
repository, grouped by task instead of by install phase, for routine
operation and debugging once the platform is up. This page does not
introduce new procedures — every command here links back to the section
that explains its prerequisites, effect, and failure handling; when in
doubt, follow the link. See [Architecture and
responsibilities](101-architecture.md) for the layer these commands belong
to, and [Primary references](801-references.md) for upstream documentation
on each tool.

## Two access modes — pick the right one

This repository uses two distinct ways to reach the cluster; commands below
are grouped so it's clear which mode each belongs to.

- **On the VPS host, over SSH, with `sudo`** — used for platform
  installation/administration commands (K3s, Flux, Headlamp RBAC, project
  onboarding). `/etc/rancher/k3s/k3s.yaml` is mode `0600`, root-owned
  ([Single-node K3s setup
  §4.2](401-k3s-setup.md#42-installation)), so these commands need `sudo`.
  `kubectl` resolves that file automatically (the K3s installer symlinks
  `/usr/local/bin/kubectl` to the K3s binary); `flux` has no such default,
  so it always needs `--kubeconfig=/etc/rancher/k3s/k3s.yaml` explicitly.
- **From the operator's own device** — used for day-to-day `kubectl`/k9s
  use once [Private cluster administration
  §5.4](501-administration.md#54-kubectl-and-k9s)'s copied kubeconfig is in
  place: `export KUBECONFIG=~/.kube/vps-k3s.yaml`, then plain `kubectl`/`k9s`
  — no `sudo`, since it's a user-owned file on a machine that isn't the
  VPS. The Flux CLI is only installed on the VPS host
  ([Flux GitOps platform §1](402-flux-gitops.md#1-installing-the-flux-cli)),
  so there is no operator's-own-device equivalent for `flux` commands.

Commands below default to the **host, `sudo`** mode unless marked
otherwise — swap in the operator's-own-device form (drop `sudo` and
`--kubeconfig=...`) if that's the session you're in.

## 1. Cluster health at a glance

```bash
sudo kubectl get nodes -o wide
sudo kubectl get pods -A
sudo kubectl top node
sudo kubectl top pod -A
sudo kubectl get events -A --sort-by=.lastTimestamp
```

Full walkthrough: [Single-node K3s setup
§4.3](401-k3s-setup.md#43-verification).

## 2. Flux quick reference

```bash
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml check
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml get sources git -A
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml get kustomizations -A

# force an immediate reconcile instead of waiting for the interval
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml reconcile source git <name> -n <PROJECT_NAMESPACE>
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml reconcile kustomization <name> -n <PROJECT_NAMESPACE> --with-source

# stop/resume reconciliation without deleting the Kustomization
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml suspend kustomization <name> -n <PROJECT_NAMESPACE>
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml resume kustomization <name> -n <PROJECT_NAMESPACE>

# controller-side troubleshooting when a Kustomization won't go Ready
sudo kubectl describe kustomization <name> -n <PROJECT_NAMESPACE>
sudo kubectl logs -n flux-system deploy/source-controller -f
sudo kubectl logs -n flux-system deploy/kustomize-controller -f
```

Full reference: [Flux GitOps platform](402-flux-gitops.md), [Private
cluster administration
§5.6](501-administration.md#56-flux-administration).

## 3. Headlamp

```bash
# generate a fresh login token (short-lived, ~1h by default — re-run on expiry)
sudo kubectl create token headlamp --namespace admin

# confirm only the scoped binding exists (no cluster-admin binding)
sudo kubectl get clusterrolebinding | grep headlamp

# access-path liveness
sudo systemctl status headlamp-port-forward.service
sudo tailscale serve status

# restart after a config or credential change
sudo systemctl restart headlamp-port-forward.service
```

Full reference: [Private cluster administration
§5.2–§5.3](501-administration.md#52-headlamp-deployment).

## 4. Pod / application logs

```bash
sudo kubectl logs -n <namespace> deploy/<name> -f
sudo kubectl logs -n <namespace> deploy/<name> -f --previous   # crashed/restarted container
sudo kubectl logs -n <namespace> -l app=<label> -f --all-containers=true --max-log-requests=10   # tail multiple pods at once
sudo kubectl exec -it -n <namespace> deploy/<name> -- sh   # last resort: shell into a running container
```

## 5. Web traffic: Traefik logs

**Controller/proxy log** (always available — startup, routing, TLS
handshake errors; no per-request detail):

```bash
sudo kubectl logs -n kube-system deploy/traefik -f
```

**Per-request access log is off by default** in K3s's bundled Traefik
chart. Enabling it is a deliberate, reviewed step — it increases log
volume — via a `HelmChartConfig` for the `traefik` chart K3s already
manages:

```bash
sudo kubectl apply -f - <<'EOF'
apiVersion: helm.cattle.io/v1
kind: HelmChartConfig
metadata:
  name: traefik
  namespace: kube-system
spec:
  valuesContent: |-
    logs:
      access:
        enabled: true
EOF
```

K3s's `helm-controller` reconciles this into the existing `traefik`
`HelmChart` and restarts the Traefik pod; wait for it to roll before
tailing:

```bash
sudo kubectl rollout status deploy/traefik -n kube-system
sudo kubectl logs -n kube-system deploy/traefik -f
```

**Revert** (remove the override, back to no access log) by deleting the
`HelmChartConfig`:

```bash
sudo kubectl delete helmchartconfig traefik -n kube-system
```

## 6. LoadBalancer (Traefik Service) traffic and source ranges

```bash
sudo kubectl get svc traefik -n kube-system -o wide
sudo kubectl describe svc traefik -n kube-system
sudo kubectl get svc traefik -n kube-system \
  -o jsonpath='{.spec.loadBalancerSourceRanges}'
sudo kubectl get events -n kube-system \
  --field-selector involvedObject.name=traefik --sort-by=.lastTimestamp
```

The `loadBalancerSourceRanges` field is kept current by a self-updating
timer, not by hand — check its status rather than editing the `Service`
directly:

```bash
sudo systemctl status update-k3s-lb-source-ranges.timer
sudo journalctl -u update-k3s-lb-source-ranges.service -n 50 --no-pager
```

Full reference: [Hardening, part 1
§4](301-hardening-bootstrap.md#4-host-firewall) for the
`loadBalancerSourceRanges` mechanism, including manual patch and rollback
commands.

The companion host-firewall (`ufw`) refresh is a separate timer:

```bash
sudo systemctl status update-cloudflare-ufw.timer
sudo journalctl -u update-cloudflare-ufw.service -n 50 --no-pager
sudo ufw status numbered
```

## 7. RBAC checks (`auth can-i`)

```bash
# generic form
sudo kubectl auth can-i <verb> <resource> \
  --as=system:serviceaccount:<namespace>:<serviceaccount> \
  -n <namespace>

# a project's flux-deployer: permitted vs. denied
sudo kubectl auth can-i patch deployments \
  --as=system:serviceaccount:project-<PROJECT_NAME>:flux-deployer \
  -n project-<PROJECT_NAME>   # expect: yes
sudo kubectl auth can-i get secrets \
  --as=system:serviceaccount:project-<PROJECT_NAME>:flux-deployer \
  -n project-<PROJECT_NAME>   # expect: no

# Headlamp: read-only, cluster-wide
sudo kubectl auth can-i list pods --as=system:serviceaccount:admin:headlamp -A   # expect: yes
sudo kubectl auth can-i delete deployments --as=system:serviceaccount:admin:headlamp -A   # expect: no
```

Full reference: [Flux GitOps platform
§9](402-flux-gitops.md#9-applying-rendered-onboarding-resources), [Private
cluster administration §5.3](501-administration.md#53-verification).

## 8. Namespaces, quota, and project status

```bash
sudo kubectl get namespaces
sudo kubectl get resourcequota,limitrange -n project-<PROJECT_NAME>
sudo kubectl describe resourcequota default-quota -n project-<PROJECT_NAME>   # shows Used vs Hard
sudo kubectl get sa,role,rolebinding -n project-<PROJECT_NAME>
sudo kubectl get gitrepositories,kustomizations -n project-<PROJECT_NAME>
```

## 9. Secrets — existence and type only, never contents

```bash
sudo kubectl get secrets -n <namespace>
sudo kubectl get secret <name> -n <namespace> -o jsonpath='{.type}{"\n"}'
```

Never `-o yaml`/`-o json` on a Secret in a shared terminal, log, or
screenshot — that prints its base64-encoded (not encrypted) data. See
[Flux GitOps platform §11](402-flux-gitops.md#11-secret-ownership) and
[Secrets and private information](secrets.md).

**Origin certificate expiry** is one narrow, safe exception: `tls.crt` is
the public certificate half (not the private key), so decoding only that
field is fine to check expiry directly from the cluster instead of the
Cloudflare dashboard:

```bash
sudo kubectl get secret cloudflare-origin-cert -n edge \
  -o jsonpath='{.data.tls\.crt}' | base64 -d | openssl x509 -noout -enddate
```

Never run the equivalent against `.data.tls\.key`.

## 10. Project onboarding (`scripts/render-project-onboarding.sh`)

Local-only — reads a config file, writes local YAML, never touches the
cluster. Run from the Dev Container or any machine with `yq`/`jq`, not
necessarily the VPS host. **`yq` must be
[mikefarah/yq](https://github.com/mikefarah/yq)** — `apt install yq` on
many Debian/Ubuntu systems installs an incompatible, similarly-named
Python tool instead, which fails with `jq: Unknown option -o`; see [Flux
GitOps platform §8](402-flux-gitops.md#8-rendering-project-onboarding-resources)
for the pinned install steps.

```bash
# 1. write the input (see Flux GitOps platform §7 for the full schema)
cat > k3s-project-onboarding.yaml <<'EOF'
project:
  name: example-project
  repository: https://github.com/example-owner/example-project
  branch: main
environments:
  - name: poc
    namespace: project-example-project-poc
    path: deploy/stage-1/poc
  - name: persistent
    namespace: project-example-project
    path: deploy/stage-1/persistent
ingress:
  public: true
  hostnames:
    - example-project.example.com
resources:
  quotaProfile: small
EOF

# 2. render — review every file it writes before continuing
scripts/render-project-onboarding.sh \
  --config k3s-project-onboarding.yaml \
  --output /tmp/example-project-onboarding

# 3. inspect what would be applied
find /tmp/example-project-onboarding -type f
cat /tmp/example-project-onboarding/deployment-target.yaml

# 4. apply (on the VPS host, per Flux GitOps platform §9)
sudo kubectl apply -f /tmp/example-project-onboarding/poc/
sudo kubectl apply -f /tmp/example-project-onboarding/persistent/
```

Re-running the render step with an edited `k3s-project-onboarding.yaml` is
always safe — it only rewrites local files; nothing is applied until step 4
runs. Full reference: [Flux GitOps platform
§7–§10](402-flux-gitops.md#7-project-onboarding-input).

## 11. Cloudflare edge verification

```bash
dig +short A <PORTFOLIO_HOSTNAME>
dig +short AAAA <PORTFOLIO_HOSTNAME>
curl -sSI https://<PORTFOLIO_HOSTNAME>/                                    # expect success, through Cloudflare
curl -sSI --resolve "<PORTFOLIO_HOSTNAME>:443:<LINODE_PUBLIC_IPV4>" \
  https://<PORTFOLIO_HOSTNAME>/ --max-time 5                               # expect failure (direct origin)
nc -zv -w5 <LINODE_PUBLIC_IPV4> 6443                                       # expect failure (API not public)
```

Full reference: [Cloudflare edge
§3](302-cloudflare-edge.md#3-verifying-the-edge-boundary).

## 12. systemd services across the platform

```bash
sudo systemctl status k3s
sudo systemctl status headlamp-port-forward.service
sudo systemctl status update-cloudflare-ufw.timer
sudo systemctl status update-k3s-lb-source-ranges.timer
sudo tailscale serve status
```

## 13. Host firewall

```bash
sudo ufw status numbered
sudo journalctl -u update-cloudflare-ufw.service -n 100 --no-pager
```

Full reference: [Hardening, part 1
§4](301-hardening-bootstrap.md#4-host-firewall).
