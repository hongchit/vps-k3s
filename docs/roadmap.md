# Roadmap

Reviewed: 2026-07-30

The project targets one Ubuntu Server 26.04 LTS Linode, sized initially at
4 GB, running a single-node K3s platform for disposable portfolio
demonstrations. See [Architecture and responsibilities](101-architecture.md)
for the layer boundaries this roadmap follows and for the file-numbering
scheme (each phase below maps to a `docs/*.md` file whose numeric prefix
matches the operator's run order).

## Phase 0: Decisions and prerequisites

- Confirm the initial 4 GB Linode plan, region, Ubuntu 26.04 LTS image, and
  whether the plan assigns a routable IPv6 address.
- Confirm a Cloudflare zone is available for the portfolio hostname(s) and a
  Tailscale tailnet is available for private administration.
- Decide the UTC maintenance window used for unattended reboots and K3s
  upgrades.
- Create and test an operator-owned SSH key outside this repository.
- Choose and record an explicit K3s version before installation.

## Phase 1: Linode foundation

- Create the instance through Cloud Manager or a separately reviewed
  provisioning workflow, with account MFA and least-privilege credentials.
- Attach a default-deny Linode Cloud Firewall with **no inbound SSH rule of
  any kind** — not even temporary. The firewall opens only TCP 443, and only
  once Phase 3 (Cloudflare edge) is configured.
- Verify Lish/Glish console access before any firewall change; the console
  is the only access path used until Tailscale is verified in Phase 2.

See [Linode foundation](201-linode-foundation.md).

## Phase 2: Hardening, part 1 — Lish bootstrap and Tailscale

- Patch the operating system and create a limited sudo-capable operator
  account, entirely over the Lish console.
- Install Tailscale immediately after the operator account and key are in
  place, and verify a directional, tagged access policy — this is the
  first and only SSH path this project ever creates.
- Run the access-path checkpoints (Lish, operator account, sudo, Tailscale
  SSH) before applying the host firewall restriction.
- Configure the host firewall, covering both IPv4 and IPv6.
- Install the self-updating host firewall script that restricts public web
  ports to Cloudflare's current ranges plus any operator-designated static
  IPs, replacing the initial unrestricted bootstrap rule.

See [Hardening, part 1: Lish bootstrap and Tailscale](301-hardening-bootstrap.md).

## Phase 3: Cloudflare edge

- Configure proxied Cloudflare `A`/`AAAA` DNS records, Full (strict) mode,
  and an Origin CA certificate — only now, because the host behind it is
  already hardened and reachable solely over Tailscale.
- Add the TCP 443 rule to the Linode Cloud Firewall.
- Verify the edge boundary: public traffic reaches the origin only through
  Cloudflare, and direct-origin, SSH, Kubernetes API, and Headlamp access
  all fail from outside the tailnet.

See [Cloudflare edge](302-cloudflare-edge.md).

## Phase 4: Hardening, part 2 — baseline services

- Verify AppArmor, configure persistent bounded logging, and enable
  unattended security updates.
- Run the full post-change and post-reboot verification drill covering
  every access-affecting change from Phases 2–4.

See [Hardening, part 2: baseline services](303-hardening-baseline.md).

## Phase 5: Single-node K3s

- Confirm host, kernel, cgroup, disk, and network prerequisites.
- Install one K3s server with `/etc/rancher/k3s/config.yaml`, embedded
  SQLite, default networking, bundled Traefik, private API access, and
  Secret encryption enabled at first start.
- Verify node readiness, system pods, DNS, ingress, and Secret encryption.
- Add namespace, RBAC, LimitRange, and ResourceQuota examples for bounded
  portfolio tenancy.

See [Single-node K3s setup](401-k3s-setup.md).

## Phase 6: Flux GitOps platform

- Install the Flux CLI and the `source-controller`/`kustomize-controller`
  pair into a dedicated `flux-system` namespace, pinned to an explicit
  version.
- Verify Flux controller and CRD readiness, and document upgrade,
  rollback, and removal/recovery procedures.
- Define the namespace-scoped, least-privilege `flux-deployer` tenancy
  model each project's Flux `Kustomization` reconciles under.
- Document the project onboarding input, the local-only render step, the
  reviewed apply step, the sanitized deployment-target descriptor, and the
  acceptance gate run before a descriptor is handed to a project.

See [Flux GitOps platform](402-flux-gitops.md).

## Phase 7: Private cluster administration

- Install kubectl and k9s against a protected kubeconfig.
- Deploy a permanent, Tailscale-only Headlamp with scoped RBAC.
- Verify Headlamp is reachable from an authorized tailnet client and
  unreachable from the public Internet.
- Document Flux health inspection, manual reconciliation, suspend/resume,
  and controller upgrade/recovery as administration tasks.

See [Private cluster administration](501-administration.md).

## Phase 8: Automated maintenance

- Confirm Ubuntu unattended-upgrades installs security updates and reboots
  only in the documented maintenance window.
- Install system-upgrade-controller and a single-server K3s upgrade Plan on
  the stable channel with concurrency one.
- Document Plan/Job monitoring, verification, and uncordon recovery.

See [Automated maintenance](601-maintenance.md).

## Phase 9: Portfolio workload handoff

- Document the namespace, resource, secret, ingress, and authentication
  checklist the Python portfolio project must satisfy.
- Record the memory, disk, retention, and concurrency checkpoints that
  trigger resizing the initial 4 GB Linode.
- Document the Flux-reconciled Git deployment path as the normal path, and
  the direct `kubectl`/`helm` procedure as an operator troubleshooting
  fallback.

See [Portfolio workload handoff](701-workload-handoff.md).

## Future phases

- Add DigitalOcean provisioning while reusing the host and K3s layers.
- Evaluate multi-node or high-availability designs only when availability
  requirements justify their additional network and datastore complexity.
