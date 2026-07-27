## 1. Reconcile Scope and Sources

- [x] 1.1 Update repository context, README, roadmap, and existing setup guidance to consistently target Ubuntu Server 26.04 LTS, one 4 GB Linode, embedded SQLite, default K3s networking, and disposable portfolio workloads.
- [x] 1.2 Review current primary Ubuntu, Linode, K3s, Cloudflare, Tailscale, Headlamp, and k9s sources; update the references document with direct links and review dates.
- [x] 1.3 Add an architecture and responsibility overview that separates provider provisioning, host hardening, K3s configuration, and Python-project-owned workloads.
- [x] 1.4 Record the explicit non-goals and the boundary prohibiting remote connections or infrastructure mutation from local validation and lifecycle scripts.

## 2. Document Linode and Cloudflare Foundation

- [x] 2.1 Document human-operated Linode prerequisites, Ubuntu 26.04 image selection, initial 4 GB plan, account MFA, credential scope, usage/transfer alerts, console recovery, and resize considerations.
- [x] 2.2 Document a default-deny Linode Cloud Firewall policy with temporary bootstrap administration access and Cloudflare-only origin HTTPS placeholders.
- [x] 2.3 Document proxied Cloudflare DNS, Full (strict) mode, Origin CA certificate creation, expiry tracking, revocation, and private-key handling outside Git.
- [x] 2.4 Document how a human verifies Cloudflare-routed HTTPS succeeds while direct public origin, SSH, Kubernetes API, and administrative UI access fail.
- [x] 2.5 Document firewall source-range review and recovery steps for stale Cloudflare ranges or an incorrect provider rule.

## 3. Document Ubuntu and Tailscale Baseline

- [x] 3.1 Write the Ubuntu 26.04 bootstrap sequence covering patches, hostname, /etc/hosts resolution, local operator timezone configuration, time synchronization, non-root operator creation, key installation, sudo verification, and minimal services.
- [x] 3.2 Add explicit checkpoints requiring a retained session, provider console, second key-authenticated session, and verified sudo before SSH restrictions are applied.
- [x] 3.3 Document Tailscale installation and a tagged, directional access policy that permits operator-to-VPS administration without granting VPS-to-operator-device access.
- [x] 3.4 Document host firewall rules compatible with K3s and Cloudflare, including private SSH/API access and prohibited public or overlay ports.
- [x] 3.5 Document AppArmor verification, persistent journald configuration, bounded log rotation, unattended security updates, and maintenance-window reboot behavior.
- [x] 3.6 Add post-change and post-reboot verification, failure handling, and provider-console recovery for every access-affecting host step.

## 4. Document the Single-Node K3s Foundation

- [x] 4.1 Select and record a reviewed initial K3s release while configuring subsequent stable-channel automated upgrades separately.
- [x] 4.2 Document human-run K3s installation with `/etc/rancher/k3s/config.yaml`, embedded SQLite, default networking, bundled Traefik, private API access, and Secret encryption enabled at first start.
- [x] 4.3 Document node, system pod, DNS, ingress, datastore, reboot persistence, API exposure, and Secret-encryption verification.
- [x] 4.4 Add public-safe namespace, service-account, RBAC, LimitRange, and ResourceQuota examples for bounded portfolio projects on a 4 GB host.
- [x] 4.5 Document secure kubeconfig and K3s token handling without placing either value, live identifiers, or encryption material in Git.
- [x] 4.6 Document K3s service inspection, uninstall/recreation, and the limitations of an unbacked single-node SQLite platform without claiming data recovery.

## 5. Document Private Cluster Administration

- [x] 5.1 Research current primary Tailscale and Headlamp guidance and select the least-complex permanent Headlamp exposure that is restricted to authorized tailnet clients.
- [x] 5.2 Add explicitly versioned Headlamp resources or Helm guidance with a ClusterIP service, dedicated service account, scoped RBAC, and no public Cloudflare ingress or public NodePort.
- [x] 5.3 Document private Headlamp endpoint verification from an authorized tailnet client and negative verification from the public Internet.
- [x] 5.4 Document installation and protected kubeconfig use for kubectl and k9s.
- [x] 5.5 Document command-line recovery through kubectl, k9s, SSH, systemd, and provider console when Headlamp is unavailable.

## 6. Document Automated Maintenance

- [x] 6.1 Document Ubuntu unattended security-update origins, schedule, reboot window placeholder, logs, verification, and the exclusion of automatic distribution upgrades.
- [x] 6.2 Select reviewed versions of the system-upgrade-controller manifests and document their privileged security impact.
- [x] 6.3 Add a single-server K3s upgrade Plan using concurrency one, cordoning, the stable channel, and a UTC maintenance-window placeholder.
- [x] 6.4 Document Plan and Job monitoring, post-upgrade node and system-workload verification, version-skew caveats, failed-job diagnosis, and manual uncordon recovery.
- [x] 6.5 Document that Headlamp and portfolio Helm releases and images remain explicitly versioned and are not updated by an automatic newest-image controller.

## 7. Define the Portfolio Workload Handoff

- [x] 7.1 Document that the Python project owns all Python, PostgreSQL/pgvector, Kestra, Prometheus, and Grafana versions and Kubernetes deployment details.
- [x] 7.2 Require all portfolio containers to run under K3s/containerd and explicitly exclude a parallel Docker Compose or host-service application stack.
- [x] 7.3 Define the consuming-project checklist for namespace ownership, explicit versions, resource bounds, secret handling, ingress classification, authentication, usage limits, and verification.
- [x] 7.4 Record Google Login and bounded cost-generating usage as requirements of the future public Python service without implementing that service here.
- [x] 7.5 Document memory, disk, metrics-retention, and concurrency checkpoints that trigger resizing the initial 4 GB Linode.

## 8. Validate and Review

- [x] 8.1 Extend local validation to detect conflicting Ubuntu targets, unsafe credential-like examples, prohibited remote operations in scripts, malformed shell examples, and invalid OpenSpec artifacts where practical.
- [x] 8.2 Run Markdown linting, shell syntax and lint checks, repository validation, secret-pattern scanning, and `openspec validate --all --strict --no-interactive`.
- [x] 8.3 Review every human-run command for prerequisites, effect, placeholders, verification, failure handling, and recovery before marking documentation complete.
- [x] 8.4 Confirm local tests make no VPS, SSH, cloud-provider, DNS, firewall, Tailscale, or Kubernetes remote connection.
- [x] 8.5 Perform a final security review ensuring no credentials, private keys, kubeconfigs, tokens, real hostnames, addresses, account identifiers, or other live infrastructure values are tracked.
