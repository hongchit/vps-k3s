# Roadmap

Reviewed: 2026-07-27

The project targets one Ubuntu Server 26.04 LTS Linode, sized initially at
4 GB, running a single-node K3s platform for disposable portfolio
demonstrations. See [Architecture and responsibilities](architecture.md) for
the layer boundaries this roadmap follows.

## Phase 0: Decisions and prerequisites

- Confirm the initial 4 GB Linode plan, region, and Ubuntu 26.04 LTS image.
- Confirm a Cloudflare zone is available for the portfolio hostname(s) and a
  Tailscale tailnet is available for private administration.
- Decide the UTC maintenance window used for unattended reboots and K3s
  upgrades.
- Create and test an operator-owned SSH key outside this repository.
- Choose and record an explicit K3s version before installation.

## Phase 1: Linode and Cloudflare foundation

- Create the instance through Cloud Manager or a separately reviewed
  provisioning workflow, with account MFA and least-privilege credentials.
- Apply a default-deny Linode Cloud Firewall with temporary bootstrap access
  before exposing services.
- Configure proxied Cloudflare DNS, Full (strict) mode, and an Origin CA
  certificate.
- Verify console access and provider recovery options before changing SSH.

See [Linode and Cloudflare foundation](linode-cloudflare.md).

## Phase 2: Ubuntu and Tailscale baseline

- Patch the operating system and create a limited sudo-capable operator
  account.
- Verify key-based access in a second session before restricting SSH.
- Install Tailscale and verify a directional, tagged access policy.
- Configure the host firewall, AppArmor, persistent bounded logging, and
  unattended security updates.

See [Ubuntu and Tailscale baseline](hardening.md).

## Phase 3: Single-node K3s

- Confirm host, kernel, cgroup, disk, and network prerequisites.
- Install one K3s server with `/etc/rancher/k3s/config.yaml`, embedded
  SQLite, default networking, bundled Traefik, private API access, and
  Secret encryption enabled at first start.
- Verify node readiness, system pods, DNS, ingress, and Secret encryption.
- Add namespace, RBAC, LimitRange, and ResourceQuota examples for bounded
  portfolio tenancy.

See [Single-node K3s setup](k3s-setup.md).

## Phase 4: Private cluster administration

- Install kubectl and k9s against a protected kubeconfig.
- Deploy a permanent, Tailscale-only Headlamp with scoped RBAC.
- Verify Headlamp is reachable from an authorized tailnet client and
  unreachable from the public Internet.

See [Private cluster administration](administration.md).

## Phase 5: Automated maintenance

- Confirm Ubuntu unattended-upgrades installs security updates and reboots
  only in the documented maintenance window.
- Install system-upgrade-controller and a single-server K3s upgrade Plan on
  the stable channel with concurrency one.
- Document Plan/Job monitoring, verification, and uncordon recovery.

See [Automated maintenance](maintenance.md).

## Phase 6: Portfolio workload handoff

- Document the namespace, resource, secret, ingress, and authentication
  checklist the Python portfolio project must satisfy.
- Record the memory, disk, retention, and concurrency checkpoints that
  trigger resizing the initial 4 GB Linode.

See [Portfolio workload handoff](workload-handoff.md).

## Future phases

- Add DigitalOcean provisioning while reusing the host and K3s layers.
- Evaluate multi-node or high-availability designs only when availability
  requirements justify their additional network and datastore complexity.
