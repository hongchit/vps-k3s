# Roadmap

Reviewed: 2026-07-26

The project begins with one Linode and keeps provider-specific provisioning
separate from reusable Ubuntu and k3s guidance.

## Phase 0: Decisions and prerequisites

- Confirm the workload, availability target, budget, region, DNS, and backup
  expectations.
- Select an Ubuntu 26.04 LTS Linode with at least the current k3s minimum of
  two CPU cores and 2 GB RAM, plus capacity for the intended workload.
- Decide which administrative IP ranges may reach SSH and the Kubernetes API.
- Create and test an operator-owned SSH key outside this repository.
- Choose and record an explicit k3s version before installation.

## Phase 1: Linode creation

- Create the instance through Cloud Manager or a separately reviewed
  provisioning workflow.
- Apply a Linode Cloud Firewall before exposing services.
- Record private operational details outside Git.
- Verify console access and provider recovery options before changing SSH.

## Phase 2: Ubuntu hardening

- Patch the operating system.
- Create a limited sudo-capable operator account.
- Verify key-based access in a second session.
- Restrict SSH only after the replacement access path is proven.
- Configure host firewall rules without exposing k3s overlay networking.
- Enable a reviewed security-update and monitoring policy.

## Phase 3: Single-node k3s

- Confirm host, kernel, cgroup, disk, and network prerequisites.
- Create a reviewed k3s configuration with explicit versioning.
- Install one server using the embedded SQLite datastore.
- Securely retrieve a least-privilege kubeconfig for administration.
- Verify system services, node readiness, DNS, storage, and ingress behavior.

## Phase 4: Operations

- Document upgrades, backups, certificate handling, log collection, monitoring,
  disaster recovery, and uninstall procedures.
- Test restoration before treating backups as dependable.
- Review security guidance and pinned versions on a regular schedule.

## Future phases

- Add DigitalOcean provisioning while reusing the host and k3s layers.
- Evaluate multi-node or high-availability designs only when availability
  requirements justify their additional network and datastore complexity.
