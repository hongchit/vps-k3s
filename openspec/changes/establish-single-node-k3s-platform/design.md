## Context

The repository currently documents a tentative single-node K3s setup on
Ubuntu 26.04 targets and stops before making the provider, edge,
administration, and maintenance decisions needed for a real host. The agreed
target is one initially 4 GB Linode used for portfolio demonstrations. Downtime
and loss of workload data are acceptable; simple configuration, controlled
exposure, secret protection, and reproducible recreation are more important
than availability.

The operator performs every provider, DNS, firewall, SSH, and remote
installation action. Repository tooling only authors and validates guidance
inside the Dev Container.

The trust and traffic boundaries are:

```text
Public client -> Cloudflare -> provider firewall -> host firewall -> Traefik

Operator device -> Tailscale -> SSH / Kubernetes API / private Headlamp

VPS -X-> operator devices
```

## Goals / Non-Goals

**Goals:**

- Produce reviewed human-run guidance for Ubuntu Server 26.04 LTS on one Linode.
- Limit public origin traffic to Cloudflare-proxied HTTPS.
- Make Tailscale the private, directional administration network.
- Install a simple K3s server using embedded SQLite and default networking.
- Encrypt Kubernetes Secrets and establish bounded multi-project foundations.
- Automate Ubuntu security updates and stable-channel K3s upgrades.
- Provide k9s and permanent Tailscale-only Headlamp access.
- Preserve a clear handoff to independently owned portfolio workloads.
- Make the platform reconstructable from public-safe documentation.

**Non-Goals:**

- High availability, multiple Kubernetes nodes, or an external K3s datastore.
- Deployment or operation of Python, PostgreSQL/pgvector, Kestra,
  Prometheus/Grafana, or other portfolio services.
- Formal data recovery objectives, off-site backups, or external object storage.
- Custom CNI, advanced network policy, GitOps, service mesh, Rancher, Vault,
  Wazuh/OSSEC, AIDE, CrowdSec, Loki, or database operators.
- Remote provisioning or configuration from repository lifecycle scripts.

## Decisions

### Separate provider, host, cluster, and workload layers

Guidance will be organized so Linode/Cloudflare actions, Ubuntu hardening, K3s
configuration, and workload handoff can be reviewed and repeated independently.
This follows the project safety boundary and makes future provider reuse
possible.

Alternative: one end-to-end bootstrap script. Rejected because it would combine
provider credentials, remote access, firewall mutation, and cluster
installation in an unsafe and difficult-to-review operation.

### Use Ubuntu Server 26.04 LTS

All guidance will target the current agreed LTS, supported through April 2031.
Implementation must reconcile package names and behavior with the Linode image
and current Ubuntu documentation.

### Establish Tailscale before removing public SSH

Bootstrap begins with provider console and temporary tightly restricted SSH.
The operator creates a non-root account, verifies key login and sudo, installs
Tailscale, and verifies a second session. Only then may public SSH and public
Kubernetes API paths be removed. Tailnet grants are directional: operator
identities may reach tagged VPS administration ports, while the VPS receives no
general grant back to user devices.

Alternative: keep SSH public with source-IP restrictions. Rejected as the
steady state because operator IPs can change and Tailscale provides the desired
private path. Provider console remains the break-glass path.

### Use Cloudflare Origin CA with Full (strict)

Cloudflare is an accepted hard dependency. Public DNS records are proxied;
provider and host firewalls allow origin HTTPS only from current Cloudflare
ranges. A Cloudflare Origin CA wildcard or explicit-host certificate terminates
TLS at Traefik. Its private key is injected as an untracked Kubernetes Secret,
and its expiry is recorded because Cloudflare does not notify on expiry.

Alternative: Let's Encrypt with cert-manager. Rejected for this phase because
it adds a controller, issuer credentials, and renewal workflow that provide
little benefit when direct origin access is intentionally unsupported.

Alternative: Cloudflare Tunnel. Deferred because direct proxied HTTPS plus
layered firewalls is simpler to understand and matches the proposed Linode
network controls.

### Use one K3s server with embedded SQLite and defaults

K3s uses `/etc/rancher/k3s/config.yaml`, embedded SQLite, default Flannel
networking and network-policy controller, and bundled Traefik. TCP 6443 is
private. Secret encryption is enabled from first installation. Namespace, RBAC,
LimitRange, and ResourceQuota examples provide bounded project tenancy without
claiming hostile multi-tenancy.

Alternative: embedded etcd or external PostgreSQL. Rejected because a single
disposable server does not justify the extra resources or operational
complexity. PostgreSQL is reserved for the Python project and is never the K3s
datastore.

Alternative: Cilium. Rejected because default networking minimizes memory and
maintenance on the 4 GB host.

### Manage every workload through K3s/containerd

The host will not install a parallel Docker Compose application stack.
PostgreSQL and all other portfolio containers arrive later as Kubernetes
workloads owned by the Python project. This avoids competing supervisors,
firewall models, and restart behavior.

### Keep Headlamp permanent but private

Headlamp runs as an explicitly versioned K3s workload with a ClusterIP service,
a dedicated service account, and scoped RBAC. Implementation guidance will
select a permanent Tailscale-only exposure method that creates no public
Cloudflare route or publicly reachable NodePort. kubectl and k9s remain
independent recovery interfaces.

Preferred exposure order:

1. A tailnet-only proxy or ingress terminating on the VPS.
2. A node-local endpoint protected by both host firewall and Tailscale policy.
3. A Kubernetes Tailscale operator only if its additional credentials and
   controller are justified during implementation research.

### Automate only the stable platform maintenance paths

Ubuntu unattended-upgrades installs security updates and may reboot during a
documented UTC window. Distribution upgrades remain human-operated.

K3s uses system-upgrade-controller with one privileged server Plan, the stable
channel, concurrency one, cordoning, and a maintenance window. Downtime is
accepted. The guidance must expose the controller's host-level privilege,
Kubernetes version-skew caveat, upgrade status, and failed-cordon recovery.

Ordinary Helm releases and workload images remain explicitly versioned. An
automatic newest-image controller is excluded because unreviewed application
upgrades create more maintenance risk than they remove.

### Optimize 4 GB resources for containment

The platform starts on a 4 GB plan and documents resizing rather than
pre-provisioning more capacity. System and workload guidance uses requests,
limits, quotas, conservative retention, and low concurrency. Monitoring must
make memory, disk, and provider transfer pressure visible before adding
portfolio workloads.

## Risks / Trade-offs

- [Single node failure stops every service] → State the limitation prominently,
  accept downtime, and make recreation steps deterministic.
- [No formal backups means application data can be lost] → Keep data recovery
  outside this phase and avoid claiming recoverability.
- [4 GB may be insufficient for Kestra, PostgreSQL, vector work, and metrics] →
  Require resource bounds and document a Linode resize checkpoint.
- [Cloudflare outage makes public services unavailable] → Accept Cloudflare as
  an explicit hard dependency and do not create a bypass path.
- [Cloudflare address ranges change] → Cite the canonical range source and
  include a periodic firewall review procedure.
- [Origin CA certificates are not publicly trusted] → Permit access only
  through Cloudflare and keep private tools on a separate Tailscale path.
- [Origin CA private-key disclosure enables origin impersonation] → Generate
  and store it outside Git, restrict file/Secret access, and document revocation.
- [Tailscale misconfiguration can remove administration] → Prove access in a
  second session before restriction and preserve Linode console recovery.
- [Automated K3s upgrades can break bundled components or leave the node
  cordoned] → Use stable plus a maintenance window and document Plan/Job
  inspection, verification, and uncordon recovery.
- [The system-upgrade-controller is highly privileged] → Install only the
  official pinned controller manifest selected during implementation and limit
  who may edit upgrade Plans.
- [Headlamp expands the administrative attack surface] → Keep it tailnet-only,
  explicitly versioned, scoped by RBAC, and non-essential to recovery.
- [Default networking is not hostile multi-tenant isolation] → Describe
  namespaces and RBAC as organizational containment, not a strong tenant
  security boundary.

## Migration Plan

1. Correct repository context and documentation to Ubuntu 26.04 and the agreed
   single-node scope.
2. Document Linode, Cloudflare, Tailscale, credential, budget, DNS, and console
   prerequisites without using real identifiers.
3. Document the provider firewall and temporary bootstrap access.
4. Document Ubuntu bootstrap, Tailscale verification, SSH safety checkpoints,
   host firewall, AppArmor, updates, logging, and reboot verification.
5. Document pinned initial K3s installation, private API access, SQLite,
   Traefik, Secret encryption, and cluster verification.
6. Document Cloudflare Origin CA creation, untracked secret injection, strict
   TLS, origin restriction, and external verification.
7. Document namespace/RBAC/resource foundations, k9s, and permanent private
   Headlamp.
8. Document automated Ubuntu and K3s maintenance, including failure handling.
9. Add the portfolio workload handoff and Linode resizing guidance.
10. Run only local repository validation. A human reviews each remote phase
    before performing it.

For a failed documentation rollout, revert the repository change. For a failed
human-operated remote phase, stop at its checkpoint, retain the current session,
restore the preceding firewall or SSH setting through that session or provider
console, and do not proceed until verification passes. A compromised VPS is
rebuilt rather than trusted in place.

## Open Questions

- During implementation research, which current Tailscale-supported mechanism
  exposes a permanent Headlamp ClusterIP with the fewest additional privileged
  components while preserving a strictly private endpoint?
- What UTC maintenance window should examples use as a placeholder before the
  operator supplies the real value outside Git?
