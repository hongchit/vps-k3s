# Ubuntu and Tailscale Baseline

Reviewed: 2026-07-27

This phase turns a freshly created Ubuntu Server 26.04 LTS Linode (see
[Linode and Cloudflare foundation](linode-cloudflare.md)) into a hardened host
ready for [Single-node K3s setup](k3s-setup.md). Every command below is run
by a human operator over SSH or console; no repository script performs any
of it.

**Safety rule**: never proceed to the next numbered step until the current
step's verification passes. If a verification fails, stop and use the
recovery procedure listed with that step — do not continue applying further
restrictions.

## 3.1 Bootstrap sequence

Connect using the bootstrap SSH rule from [Linode and Cloudflare
foundation](linode-cloudflare.md#22-default-deny-linode-cloud-firewall)
(temporary source-IP-restricted TCP 22, root or the Linode-provided default
user).

1. **Patch the system**:

   ```bash
   sudo apt update
   sudo apt full-upgrade -y
   sudo reboot
   ```

   Reconnect after reboot before continuing.

2. **Set a stable, unique hostname and update `/etc/hosts`**:

   ```bash
   sudo hostnamectl set-hostname <HOST_NAME>
   ```

   Update `/etc/hosts` to map loopback and IP addresses to `<HOST_NAME>` (and optional FQDN `<HOST_NAME>.<DOMAIN>`) to prevent `sudo` resolution warnings and ensure proper local name resolution:

   ```text
   127.0.0.1 localhost
   127.0.1.1 <HOST_NAME>
   <LINODE_PUBLIC_IP> <HOST_NAME>.<DOMAIN> <HOST_NAME>
   <LINODE_IPV6_ADDRESS> <HOST_NAME>.<DOMAIN> <HOST_NAME>
   ```

   Use a placeholder, non-identifying hostname in any example committed to
   this repository; the real value stays outside Git per [Secrets and
   private information](secrets.md).

3. **Set local operator timezone and verify time synchronization**:

   Set the timezone to match the local operator's timezone (e.g. `America/New_York`, `America/Toronto`, `Europe/London`, `Asia/Tokyo`, `Asia/Hong_Kong`):

   ```bash
   # List available timezones: timedatectl list-timezones
   sudo timedatectl set-timezone '<OPERATOR_TIMEZONE>'
   ```

   Then verify time synchronization (Ubuntu 26.04 uses `systemd-timesyncd` by default):

   ```bash
   timedatectl status
   ```

   Confirm `Time zone: <OPERATOR_TIMEZONE>`, `System clock synchronized: yes`, and `NTP service: active`.

4. **Create the non-root operator account**:

   ```bash
   sudo adduser <OPERATOR_USER>
   sudo usermod -aG sudo <OPERATOR_USER>
   ```

5. **Install the operator's public SSH key** (generated and tested outside
   this repository, per the roadmap's Phase 0):

   ```bash
   sudo -u <OPERATOR_USER> mkdir -p /home/<OPERATOR_USER>/.ssh
   sudo -u <OPERATOR_USER> chmod 700 /home/<OPERATOR_USER>/.ssh
   echo '<OPERATOR_PUBLIC_KEY>' | sudo -u <OPERATOR_USER> tee -a /home/<OPERATOR_USER>/.ssh/authorized_keys
   sudo -u <OPERATOR_USER> chmod 600 /home/<OPERATOR_USER>/.ssh/authorized_keys
   ```

6. **Verify sudo** works for the new account before ending the original
   session — see the checkpoint sequence in
   [3.2](#32-checkpoints-before-restricting-access).

7. **Disable services not required** by this platform (adjust for the
   actual Linode image's defaults; verify a service is genuinely unused
   before disabling it):

   ```bash
   systemctl list-unit-files --state=enabled
   ```

## 3.2 Checkpoints before restricting access

SSH and firewall restrictions are applied **only** after every checkpoint
below passes, in order, without closing the original bootstrap session:

1. **Retained session**: the original bootstrap SSH (or Lish/Glish console)
   session from [3.1](#31-bootstrap-sequence) stays open and unused as a
   fallback throughout the remaining checkpoints.
2. **Provider console verified**: confirm Lish/Glish access from Cloud
   Manager works right now, independent of SSH (already checked in [Linode
   and Cloudflare foundation](linode-cloudflare.md#21-linode-prerequisites),
   re-verify here since it is the ultimate recovery path).
3. **Second key-authenticated session**: from a *second* terminal, open a
   new SSH session as `<OPERATOR_USER>` using the installed key:

   ```bash
   ssh <OPERATOR_USER>@<LINODE_PUBLIC_IP>
   ```

   Confirm login succeeds without a password prompt.
4. **Verified sudo**: in that second session, confirm sudo works:

   ```bash
   sudo whoami   # must print: root
   ```

5. **Verified Tailscale access**: complete [3.3](#33-tailscale-installation-and-access-policy)
   and open a *third* session over Tailscale before touching public SSH
   exposure.

Only after all five checkpoints pass may [3.4](#34-host-firewall)'s SSH
restriction be applied. If any checkpoint fails, stop, keep the original
session open, and fix the failure using that session or the provider
console before retrying.

## 3.3 Tailscale installation and access policy

1. **Install Tailscale** (official installer, run interactively so the
   operator reviews it):

   ```bash
   curl -fsSL https://tailscale.com/install.sh | sh
   sudo tailscale up --ssh=false --advertise-tags=tag:vps
   ```

   `--ssh=false` is deliberate: this platform uses OpenSSH over Tailscale's
   network path, not Tailscale SSH, to keep one consistent SSH
   configuration and audit trail. Authenticate the node via the printed
   login URL in the tailnet the operator controls.

2. **Tag the node** `tag:vps` (or the tag configured in the tailnet's ACL)
   so its access policy is defined by tag, not by individual node identity.

3. **Define a directional ACL grant** in the Tailscale admin console (or
   `tailscale.json`/ACL policy file) so operator devices can reach the VPS,
   but the VPS cannot reach operator devices:

   ```jsonc
   {
     "tagOwners": {
       "tag:vps": ["autogroup:admin"],
       "tag:operator": ["autogroup:admin"]
     },
     "grants": [
       {
         "src": ["tag:operator"],
         "dst": ["tag:vps"],
         "ip": ["22", "6443", "<HEADLAMP_PORT>"]
       }
     ]
   }
   ```

   There is no grant with `src: ["tag:vps"]`, so the VPS has no path to
   `tag:operator` devices — satisfying the directional requirement in
   [Architecture and responsibilities](architecture.md#trust-and-traffic-boundary).
   Tag the operator's own administrative devices `tag:operator`.

4. **Verify** from an authorized tailnet client:

   ```bash
   tailscale status
   ssh <OPERATOR_USER>@<VPS_TAILSCALE_IP_OR_MAGICDNS_NAME>
   ```

   This is the "third session" required by checkpoint 5 in
   [3.2](#32-checkpoints-before-restricting-access).

5. **Verify the negative case** from the VPS itself: attempt to reach an
   operator device's Tailscale IP and confirm it is denied by the ACL
   (expect a timeout or connection refused, not a successful connection).

## 3.4 Host firewall

Configure `ufw` (or `nftables`, if preferred) on the host, layered
underneath the Linode Cloud Firewall from [Linode and Cloudflare
foundation](linode-cloudflare.md#22-default-deny-linode-cloud-firewall):

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow in on tailscale0 to any port 22 proto tcp
sudo ufw allow in on tailscale0 to any port 6443 proto tcp
sudo ufw allow 443/tcp
sudo ufw enable
```

Rules:

- **SSH (22)** and the **Kubernetes API (6443)** are allowed only on the
  `tailscale0` interface — never from the public interface, even though the
  provider firewall also restricts them. This is defense in depth.
- **HTTPS (443)** is allowed publicly at the host level because the
  provider firewall already restricts its source to Cloudflare ranges; the
  host does not duplicate an IP allowlist that would need independent
  upkeep, but Traefik itself only serves configured hostnames.
- **Do not** open the Flannel VXLAN port (UDP 8472) or any other K3s overlay
  port publicly; K3s's default networking only requires these between
  cluster nodes, and this is a single-node cluster with no other nodes to
  reach it from.
- **Do not** open TCP 6443 or 22 on the public interface under any
  circumstance in the steady state, including temporarily — use Tailscale
  or the provider console instead.

Once this rule set is applied and verified (checkpoint 5 already confirmed
Tailscale SSH works), remove the temporary bootstrap SSH rule from the
Linode Cloud Firewall (task 2.2's temporary rule).

## 3.5 AppArmor, logging, and updates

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

3. **Enable unattended security updates**:

   ```bash
   sudo apt install -y unattended-upgrades
   sudo dpkg-reconfigure -plow unattended-upgrades
   ```

   Configuration and the maintenance-window reboot policy are documented in
   full, including verification, in [Automated
   maintenance](maintenance.md#61-ubuntu-unattended-security-updates) —
   this step installs the package; that document defines the schedule and
   window.

## 3.6 Post-change and post-reboot verification

After **every** access-affecting change in this document (SSH restriction,
firewall rule, Tailscale policy), verify before moving to the next step:

```bash
# SSH: confirm only the operator account and only key auth are permitted
sudo sshd -t                       # validates config syntax before any reload
sudo grep -E '^(PermitRootLogin|PasswordAuthentication)' /etc/ssh/sshd_config

# Tailscale: confirm the node is connected and tagged correctly
tailscale status --json | jq '.Self.Tags'

# Host firewall: confirm the expected rule set
sudo ufw status verbose
```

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

**Failure handling and recovery**: if any post-change or post-reboot check
fails:

1. Do not proceed to the next task or document.
2. If SSH over Tailscale is unreachable, use the Linode Lish/Glish console
   (verified in [Linode and Cloudflare
   foundation](linode-cloudflare.md#21-linode-prerequisites)) to log in
   locally and inspect `journalctl -u ssh -u tailscaled -u ufw`.
3. Revert the specific change that preceded the failure (for example,
   restore the previous `sshd_config` or `ufw` rule) from the console
   session, then re-verify.
4. If the host is unrecoverable through the console, treat it as
   compromised or broken and rebuild from [Linode and Cloudflare
   foundation](linode-cloudflare.md) rather than continuing to patch it in
   place — consistent with the migration plan's "rebuild rather than trust
   in place" principle.
