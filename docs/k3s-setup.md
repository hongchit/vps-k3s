# Single-Node k3s Setup

Reviewed: 2026-07-26

The initial architecture is one Ubuntu 26.04 LTS server running the k3s control
plane, agent, and embedded SQLite datastore. It is intended for learning and
small workloads, not high availability.

## Before installation

A human operator should verify:

- at least two CPU cores and 2 GB RAM, plus workload capacity;
- SSD-backed storage and sufficient free space;
- unique hostname, modern kernel, cgroups, and systemd;
- outbound access for required downloads and images;
- deliberate firewall treatment for TCP 6443 and workload ingress;
- a secure path to store the resulting kubeconfig outside Git;
- an explicit k3s release selected from official release information.

## Installation shape

The official k3s installer can install and register a systemd service. A future
OpenSpec proposal should replace the placeholders below with a reviewed,
explicit version and configuration:

```bash
curl -sfL https://get.k3s.io |
  INSTALL_K3S_VERSION="<K3S_VERSION>" \
  sh -s - server
```

Before a human runs it, the proposal must document:

- why the selected version is appropriate;
- the integrity and trust decision for the installer;
- required server configuration in `/etc/rancher/k3s/config.yaml`;
- packaged components retained or disabled;
- firewall changes and administrative access;
- verification, upgrade, backup, and uninstall paths.

Do not place tokens in command history or make kubeconfig world-readable.

## Verification checklist

After a human-operated installation:

```bash
sudo systemctl status k3s
sudo k3s kubectl get nodes -o wide
sudo k3s kubectl get pods --all-namespaces
sudo k3s kubectl cluster-info
```

The operator should also verify:

- the node reports `Ready`;
- CoreDNS and other selected packaged components are healthy;
- local-path storage matches the workload's durability expectations;
- ingress exposure matches the cloud and host firewall policy;
- reboot persistence works;
- backup and recovery steps are documented and tested.

## Configuration changes

Prefer a reviewed configuration file over a long collection of installer
environment variables. Re-running the installer can replace persisted
environment settings if options are omitted, while configuration-file values
remain separately managed.
