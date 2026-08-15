# Automated Maintenance

Reviewed: 2026-07-30

This phase automates the two maintenance paths the design accepts as safe to
run unattended — Ubuntu security updates and K3s stable-channel upgrades —
while keeping Headlamp and portfolio workloads on explicit, human-reviewed
versions. See [Architecture and responsibilities](101-architecture.md) for the
maintenance-window placeholder referenced throughout, which the operator
replaces with a real UTC window outside Git.

A third unattended `systemd` timer exists on this host — the daily
Cloudflare/designated-IP `ufw` rule refresh — but it's a host-firewall
concern, not an update/upgrade path, so it's documented in [Hardening, part
1 §4](301-hardening-bootstrap.md#4-host-firewall) rather than here.

## 6.1 Ubuntu unattended security updates

[Hardening, part 2](303-hardening-baseline.md#1-apparmor-logging-and-updates)
installs `unattended-upgrades`. Configure it in
`/etc/apt/apt.conf.d/50unattended-upgrades`:

```text
Unattended-Upgrade::Allowed-Origins {
    "${distro_id}:${distro_codename}-security";
};
Unattended-Upgrade::Remove-Unused-Dependencies "true";
Unattended-Upgrade::Automatic-Reboot "true";
Unattended-Upgrade::Automatic-Reboot-Time "<MAINTENANCE_WINDOW_HHMM>";
```

* Time follows server Timezone. e.g. "03:30" for local time

Only the `-security` origin is enabled — no `-updates` or `-backports`
origin — so this stays within security patching and never performs a
distribution release upgrade. Confirm release upgrades remain human-operated:

```bash
cat /etc/update-manager/release-upgrades   # Prompt=never for LTS releases
```

**Schedule**: `/etc/apt/apt.conf.d/20auto-upgrades` controls the daily
timer:

```text
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
```

The systemd timer `apt-daily-upgrade.timer` runs unattended-upgrades once
daily at a randomized time; the `Automatic-Reboot-Time` setting above is
what constrains any *reboot* to the documented `<MAINTENANCE_WINDOW_UTC_HHMM>`
window, independent of when the package update itself runs.

**Logs and verification**:

```bash
cat /var/log/unattended-upgrades/unattended-upgrades.log
sudo unattended-upgrade --dry-run --debug   # simulate without changing the system
uptime -s                                   # confirm a reboot occurred in the expected window, if one was needed
```

## 6.2 system-upgrade-controller

Select and record an explicit, reviewed version of Rancher's
`system-upgrade-controller` manifest (check the [current
release](https://github.com/rancher/system-upgrade-controller/releases)
before recording a version here):
`SYSTEM_UPGRADE_CONTROLLER_VERSION="<SUC_VERSION>"`.

```bash
sudo k3s kubectl apply -f \
  "https://github.com/rancher/system-upgrade-controller/releases/download/${SYSTEM_UPGRADE_CONTROLLER_VERSION}/system-upgrade-controller.yaml"
sudo k3s kubectl apply -f \
  "https://github.com/rancher/system-upgrade-controller/releases/download/${SYSTEM_UPGRADE_CONTROLLER_VERSION}/crd.yaml"
```

**Privileged security impact**: the controller runs with a `ServiceAccount`
bound to a broad `ClusterRole` and schedules Jobs that mount the host's
`/` and run privileged containers to replace the K3s binary and restart the
service — this is inherent to how K3s upgrades itself, not a misconfiguration.
Treat this manifest with the same review care as cluster-admin access: apply
only the official pinned manifest above, and restrict who may create or edit
`Plan` resources in the `system-upgrade` namespace via RBAC, since a `Plan`
is effectively an arbitrary privileged-Job scheduler.

## 6.3 K3s upgrade Plan

```yaml
apiVersion: upgrade.cattle.io/v1
kind: Plan
metadata:
  name: k3s-server
  namespace: system-upgrade
spec:
  concurrency: 1
  cordon: true
  channel: https://update.k3s.io/v1-release/channels/stable
  serviceAccountName: system-upgrade
  nodeSelector:
    matchExpressions:
      - key: node-role.kubernetes.io/master
        operator: In
        values: ["true"]
  window:
    days: ["<MAINTENANCE_WINDOW_DAY>"]
    startTime: "<MAINTENANCE_WINDOW_UTC_HHMM>"
    endTime: "<MAINTENANCE_WINDOW_UTC_HHMM_END>"
  upgrade:
    image: rancher/k3s-upgrade
```

* `concurrency: 1` and `cordon: true` are required even for a single node:
  cordoning prevents new Pods from scheduling onto the node mid-upgrade.
* `channel: .../stable` matches the initial version selection in [Single-node
  K3s setup](401-k3s-setup.md#41-selecting-the-initial-k3s-release) so the first
  automated upgrade is a normal one-minor-version step, not a large jump.
* The `window` fields are a placeholder pattern; `system-upgrade-controller`
  does not natively enforce a time window on `Plan` resources in the same way
  `unattended-upgrades` does — if the installed controller version lacks
  native window support, gate the `Plan` with a `CronJob` that
  applies/removes a `spec.suspend`-style annotation, or confirm current
  controller documentation for a supported window mechanism before relying
  on the fields above literally. Record the confirmed mechanism here once
  verified against the pinned controller version from [6.2](#62-system-upgrade-controller).

## 6.4 Monitoring, verification, and failure handling

**Inspect Plans and Jobs**:

```bash
sudo k3s kubectl get plans -n system-upgrade
sudo k3s kubectl get jobs -n system-upgrade
sudo k3s kubectl logs -n system-upgrade -l upgrade.cattle.io/plan=k3s-server --tail=200
```

**Post-upgrade verification** (repeat the checks from [Single-node K3s
setup](401-k3s-setup.md#43-verification)):

```bash
sudo k3s kubectl get nodes -o wide          # confirm Ready and the new version
sudo k3s kubectl get pods --all-namespaces  # confirm system workloads recovered
sudo k3s kubectl get node <NODE_NAME> -o jsonpath='{.spec.taints}'   # confirm uncordoned
```

**Version-skew caveat**: Kubernetes supports a maximum of one minor-version
skew between the API server and kubelet during a rolling upgrade. On a
single-node cluster this window is brief since there is only one kubelet,
but if an upgrade Job stalls partway, kubectl/Headlamp compatibility with
the in-progress API version should still be assumed to follow the standard
one-minor-version-skew policy — do not manually apply a resource whose API
version requires a kubelet newer than what is currently running.

**Failed-job diagnosis**:

```bash
sudo k3s kubectl describe job -n system-upgrade -l upgrade.cattle.io/plan=k3s-server
sudo journalctl -u k3s -n 200 --no-pager
```

**Manual uncordon recovery** — if a failed Job leaves the node cordoned:

```bash
sudo k3s kubectl get node <NODE_NAME> -o jsonpath='{.spec.unschedulable}'
sudo k3s kubectl uncordon <NODE_NAME>
```

Only uncordon after confirming the node is otherwise healthy (`kubectl get
nodes` shows `Ready`, `journalctl -u k3s` shows no crash loop); uncordoning
a broken node just resumes scheduling workloads onto it.

## 6.5 Workloads remain explicitly versioned

`system-upgrade-controller` upgrades **only** the K3s binary and its bundled
components (Traefik, CoreDNS, etc., as pinned by that K3s release) — it does
not touch application workloads. Headlamp
([5.2](501-administration.md#52-headlamp-deployment)) and every portfolio Helm
release or container image
([Portfolio workload handoff](701-workload-handoff.md)) use explicit, pinned
versions supplied by their owning guidance or project. No automatic
newest-image controller (e.g., Keel, Flux image-automation) is installed by
this platform; upgrading Headlamp or a portfolio workload is always a
reviewed, deliberate `helm upgrade` or manifest change.
