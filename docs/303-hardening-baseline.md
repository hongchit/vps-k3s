# Hardening, Part 2: Baseline Services

Reviewed: 2026-07-30

This phase finishes the host baseline started in [Hardening, part
1](301-hardening-bootstrap.md): AppArmor verification, persistent bounded
logging, and unattended security updates. It runs after [Cloudflare
edge](302-cloudflare-edge.md) in this project's numbered file sequence, but
none of its steps depend on or gate Cloudflare configuration — they could be
performed at any point after [Hardening, part
1](301-hardening-bootstrap.md) is complete. Every command below is run by a
human operator over Tailscale SSH; no repository script performs any of it.

## 1. AppArmor, logging, and updates

1. **Verify AppArmor** is active (Ubuntu Server enables it by default):

   ```bash
   sudo aa-status
   ```

   Confirm the summary reports AppArmor is loaded with enforced profiles.
   Do not disable it.

2. **Configure persistent journald logging** with a bounded size, in
   `/etc/systemd/journald.conf.d/persistent-bounded.conf`:

   ```ini
   [Journal]
   Storage=persistent
   SystemMaxUse=500M
   MaxRetentionSec=90day
   ```

   ```bash
   sudo systemctl restart systemd-journald
   ```

   Verify the settings took effect:

   ```bash
   journalctl --disk-usage
   sudo systemctl show systemd-journald --property=ActiveState
   ```

   Expect `ActiveState=active` and a disk-usage figure trending toward, but
   not exceeding, `500M` over time.

3. **Enable unattended security updates**:

   ```bash
   sudo apt install -y unattended-upgrades
   sudo dpkg-reconfigure -plow unattended-upgrades
   ```

   Configuration and the maintenance-window reboot policy are documented in
   full, including verification, in [Automated
   maintenance](601-maintenance.md#61-ubuntu-unattended-security-updates) —
   this step installs the package; that document defines the schedule and
   window.

   Verify the package is installed and its timer is enabled:

   ```bash
   dpkg -l unattended-upgrades | grep '^ii'
   systemctl is-enabled apt-daily-upgrade.timer
   ```

   Expect `ii  unattended-upgrades` and `enabled`.

## 2. Post-change and post-reboot verification

After **every** access-affecting change across [Hardening, part
1](301-hardening-bootstrap.md) and this file (SSH restriction, firewall
rule, Tailscale policy, AppArmor, logging, updates), verify before moving to
the next step:

```bash
# SSH: confirm only the operator account and only key auth are permitted
sudo sshd -t                       # validates config syntax before any reload
sudo grep -E '^(PermitRootLogin|PasswordAuthentication)' /etc/ssh/sshd_config

# Tailscale: confirm the node is connected and tagged correctly
tailscale status --json | jq '.Self.Tags'

# Host firewall: confirm the expected rule set, including IPv6 variants
sudo ufw status verbose
```

Expect `PermitRootLogin no` (or `prohibit-password`) and
`PasswordAuthentication no`, `["tag:vps"]` from the Tailscale check, and
`22/tcp` / `6443/tcp` restricted to `tailscale0` (both `Anywhere` and
`Anywhere (v6)`) from the firewall check.

After a reboot (bootstrap patching, kernel update, or a later unattended
maintenance reboot), verify:

```bash
uptime -s                          # confirm the reboot actually happened
timedatectl status                 # time sync recovered
sudo aa-status                     # AppArmor still enforced
tailscale status                   # tailnet reconnected
sudo ufw status verbose            # firewall rules persisted
ssh <OPERATOR_USER>@<VPS_TAILSCALE_IP_OR_MAGICDNS_NAME> true   # from a second host
```

Expect every command to report the same healthy state confirmed
immediately after configuration, with no manual re-application needed — a
persisted, reproducible baseline is the point of this file.

**Failure handling and recovery**: if any post-change or post-reboot check
fails:

1. Do not proceed to the next task or document.
2. If SSH over Tailscale is unreachable, use the Linode Lish/Glish console
   (verified in [Linode
   foundation](201-linode-foundation.md#1-linode-prerequisites)) to log in
   locally and inspect `journalctl -u ssh -u tailscaled -u ufw`.
3. Revert the specific change that preceded the failure (for example,
   restore the previous `sshd_config` or `ufw` rule) from the console
   session, then re-verify.
4. If the host is unrecoverable through the console, treat it as
   compromised or broken and rebuild from [Linode
   foundation](201-linode-foundation.md) rather than continuing to patch it
   in place — consistent with the migration plan's "rebuild rather than
   trust in place" principle.

Continue to [Single-node K3s setup](401-k3s-setup.md).
