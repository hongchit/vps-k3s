# Ubuntu Hardening Guide

Reviewed: 2026-07-26

This is a safety-oriented starting point for a human operator. Exact commands
and firewall rules require a reviewed OpenSpec change because an incorrect
sequence can remove administrative access.

## Safety checkpoints

Before changing SSH or firewall policy:

1. Confirm Linode console access and recovery procedures.
2. Keep the current administrative session open.
3. Create a limited operator account with only the required sudo access.
4. Add the operator's public SSH key.
5. Open a second session and verify login plus controlled sudo access.
6. Confirm the cloud firewall and host firewall both allow the verified
   administrative source.
7. Only then consider disabling password authentication or direct root login.

If any checkpoint fails, stop and restore the previous working configuration
from the still-open session or provider console.

## Baseline topics

A hardening proposal should cover:

- installation of current Ubuntu security updates;
- time synchronization and a stable unique hostname;
- a limited administrative account and key-based SSH;
- SSH configuration validation with `sshd -t` before reload;
- Linode Cloud Firewall rules and host firewall rules;
- unattended security-update policy and reboot expectations;
- log review, authentication alerts, and optional brute-force protection;
- backup, recovery, and provider-console access;
- removal or disabling of services that are not required.

## Network policy

Use layered controls:

- Restrict SSH to known administrative source ranges.
- Restrict TCP 6443, the Kubernetes API, to required administrative or node
  sources.
- Expose HTTP and HTTPS only when workloads require them.
- Never expose the Flannel VXLAN port, UDP 8472, to the public internet.
- Review k3s pod and service CIDRs before creating host firewall rules.

The exact policy depends on cluster topology, ingress design, and operator
network addresses. Store real addresses outside Git.

## Deliberate exclusions

This foundation does not select a compliance benchmark, replace the Ubuntu
kernel, configure intrusion prevention, or claim production hardening. Those
choices require a threat model and a separate OpenSpec proposal.
