# Hardening, Part 1: Lish Bootstrap and Tailscale

Reviewed: 2026-07-30

This phase turns a freshly created Ubuntu Server 26.04 LTS Linode (see
[Linode foundation](201-linode-foundation.md)) into a host reachable only
over Tailscale, using **only the Linode Lish console** — no public SSH rule
is ever created on the Linode Cloud Firewall. Once this file's steps are
complete, [Cloudflare edge](302-cloudflare-edge.md) configures public
ingress, and [Hardening, part 2](303-hardening-baseline.md) finishes the
remaining host baseline (AppArmor, logging, unattended updates). Every
command below is run by a human operator over the Lish console or, once
established, Tailscale SSH; no repository script performs any of it.

**Safety rule**: never proceed to the next numbered step until the current
step's verification passes. If a verification fails, stop and use the
recovery procedure listed with that step — do not continue applying further
restrictions.

## 1. Lish bootstrap sequence

Connect using the Lish console verified in [Linode foundation: Linode
prerequisites](201-linode-foundation.md#1-linode-prerequisites) (Cloud
Manager → the Linode → Launch Console). Log in as `root` or the
Linode-provided default user.

1. **Patch the system**:

   ```bash
   sudo apt update
   sudo apt full-upgrade -y
   sudo reboot
   ```

   Reconnect over Lish after reboot before continuing.

   ```bash
   uptime -s   # confirm the reboot actually happened
   ```

2. **Set a stable, unique hostname and update `/etc/hosts`**:

   ```bash
   sudo hostnamectl set-hostname <HOST_NAME>
   ```

   Update `/etc/hosts` to map loopback and both address families to
   `<HOST_NAME>` (and optional FQDN `<HOST_NAME>.<DOMAIN>`) to prevent
   `sudo` resolution warnings and ensure proper local name resolution.
   Include the IPv6 line whenever the Linode has a routable IPv6 address
   (confirmed in [Linode foundation, step
   1](201-linode-foundation.md#1-linode-prerequisites)):

   ```text
   127.0.0.1 localhost
   127.0.1.1 <HOST_NAME>
   <LINODE_PUBLIC_IPV4> <HOST_NAME>.<DOMAIN> <HOST_NAME>
   <LINODE_PUBLIC_IPV6> <HOST_NAME>.<DOMAIN> <HOST_NAME>
   ```

   Use a placeholder, non-identifying hostname in any example committed to
   this repository; the real value stays outside Git per [Secrets and
   private information](secrets.md).

   Verify both address families resolve locally:

   ```bash
   getent hosts <HOST_NAME>
   ```

   Expect two lines back: the IPv4 address and, if configured, the IPv6
   address, both mapped to `<HOST_NAME>` (and `<HOST_NAME>.<DOMAIN>` if
   used).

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

   Verify the account and group membership:

   ```bash
   id <OPERATOR_USER>
   ```

   Expect `groups=...(sudo)` in the output.

5. **Install the operator's public SSH key** (generated and tested outside
   this repository, per the roadmap's Phase 0). This key is used only for
   Tailscale SSH in step [2](#2-tailscale-installation-and-access-policy); it
   is not exposed to the public interface at any point:

   ```bash
   sudo -u <OPERATOR_USER> mkdir -p /home/<OPERATOR_USER>/.ssh
   sudo -u <OPERATOR_USER> chmod 700 /home/<OPERATOR_USER>/.ssh
   echo '<OPERATOR_PUBLIC_KEY>' | sudo -u <OPERATOR_USER> tee -a /home/<OPERATOR_USER>/.ssh/authorized_keys
   sudo -u <OPERATOR_USER> chmod 600 /home/<OPERATOR_USER>/.ssh/authorized_keys
   ```

   Verify permissions:

   ```bash
   sudo -u <OPERATOR_USER> stat -c '%a %n' /home/<OPERATOR_USER>/.ssh /home/<OPERATOR_USER>/.ssh/authorized_keys
   ```

   Expect `700 /home/<OPERATOR_USER>/.ssh` and `600
   /home/<OPERATOR_USER>/.ssh/authorized_keys`.

6. **Verify sudo** works for the new account before ending the original
   Lish session — see the checkpoint sequence in
   [3](#3-checkpoints-before-restricting-access).

7. **Disable services not required** by this platform (adjust for the
   actual Linode image's defaults; verify a service is genuinely unused
   before disabling it):

   ```bash
   systemctl list-unit-files --state=enabled
   ```

## 2. Tailscale installation and access policy

Perform this step immediately after step [1](#1-lish-bootstrap-sequence),
and before any SSH/firewall restriction. Step 1 below (defining the ACL
tags) is done from the operator's own browser against the Tailscale admin
console; steps 2 onward return to the **same** Lish session used for
bootstrap. Proving Tailscale SSH works is the reason the checkpoints in
[3](#3-checkpoints-before-restricting-access) can later confirm it is safe
to rely on Tailscale as the only ongoing administrative access path.

1. **Define the tags in the tailnet's ACL policy first**, from the
   Tailscale admin console (Access Controls → edit the policy file) — this
   must happen **before** installing Tailscale on the VPS. A tag cannot be
   advertised by a device, or granted access to anything, until it exists
   in `tagOwners`:

   ```jsonc
   {
     "tagOwners": {
       "tag:vps": ["autogroup:admin"],
       "tag:operator": ["autogroup:admin"]
     }
   }
   ```

   **Tag owner**: `autogroup:admin` (the tailnet's admin users) owns both
   tags here — deliberately the same owner for `tag:vps` and `tag:operator`,
   not split. For a single-operator tailnet this resolves to just the
   operator's own account, and it doesn't hardcode an email address that
   would need updating if the account changes.

   `tag:operator` is not just a label: it's what step 4's grant below uses
   as its `src`, so whoever can apply it to a device is deciding which
   devices get SSH/Kubernetes-API/Headlamp access to the VPS. That makes it
   exactly as sensitive as `tag:vps` itself, so it needs the same trust
   level, not a looser one — hence the same owner for both.

   Split the two only if there's a concrete reason to trust someone with
   one but not the other, for example:
   - **Multiple admins, but tighter control over who can designate
     "operator" devices**: restrict `tag:operator` to a specific account
     (`["operator@example.com"]`) or a `group:` (if the plan supports
     groups) while leaving `tag:vps` on the broader `autogroup:admin`.
   - **Delegating server rebuilds without delegating admin-device trust**:
     let a co-admin manage `tag:vps` (rebuild/replace VPS nodes) without
     letting them unilaterally tag their own device `tag:operator` and grant
     it SSH into the VPS.

   Neither case applies to this project's single-operator design, so both
   tags stay on `autogroup:admin` as shown above.

   Save the policy. There is no CLI check for "does this tag exist" before
   a device advertises it — the practical verification is that the policy
   file saves without a validation error in the admin console, and that
   step 2's `--advertise-tags` below succeeds instead of erroring.

2. **Install Tailscale** (official installer, run interactively so the
   operator reviews it):

   ```bash
   curl -fsSL https://tailscale.com/install.sh | sh
   sudo tailscale up --ssh=false --advertise-tags=tag:vps
   ```

   `--ssh=false` is deliberate: this platform uses OpenSSH over Tailscale's
   network path, not Tailscale SSH, to keep one consistent SSH
   configuration and audit trail. Authenticate the node via the printed
   login URL in the tailnet the operator controls. Because the operator's
   account owns `tag:vps` (step 1), the tag applies immediately — no
   separate manual approval step is needed. If this command instead errors
   with something like "tag not permitted" or the node comes up untagged,
   the tag was not correctly defined in `tagOwners` yet — go back to step 1.

   Verify the node is up and tagged:

   ```bash
   tailscale status
   tailscale status --json | jq '.Self.Tags'
   ```

   Expect the local node listed with a `100.x.x.x` tailnet IP and no `-`
   (offline) marker from the first command, and `["tag:vps"]` from the
   second.

3. **Tag the operator's own administrative devices** `tag:operator` from
   the admin console (Machines → the device → Edit ACL tags), or by running
   `tailscale up --advertise-tags=tag:operator` on that device if it
   already owns the tag per step 1's `tagOwners` entry.

4. **Define the directional ACL grant** (the tags already exist from step
   1, so this only adds the `grants` array) so operator devices can reach
   the VPS, but the VPS cannot reach operator devices:

   ```jsonc
   {
     "grants": [
       {
         "src": ["tag:operator"],
         "dst": ["tag:vps"],
         "ip": ["22", "6443", "443"]
       }
     ]
   }
   ```

   Port `443` here is the tailnet-facing port Headlamp is published on via
   `tailscale serve --https=443` (see [Private cluster
   administration](501-administration.md#publishing-headlamp-over-tailscale)),
   not any internal container port. There is no grant with
   `src: ["tag:vps"]`, so the VPS has no path to `tag:operator` devices —
   satisfying the directional requirement in [Architecture and
   responsibilities](101-architecture.md#trust-and-traffic-boundary).

   **If using the admin console's visual grant editor** instead of editing
   the policy file directly, the fields above map to:

   | Field | Value | Why |
   | --- | --- | --- |
   | Source | `tag:operator` | Only tagged operator devices may initiate |
   | Destination | `tag:vps` | The single VPS host |
   | Protocol / Ports | TCP `22`, `6443`, `443` | SSH, Kubernetes API, Headlamp |
   | Device posture (Advanced) | none/unset | This platform does not implement device posture checks (no MDM/EDR integration) — leaving it unset means the grant is not conditioned on one |
   | Via (Advanced) | none/unset | `via` routes traffic through a subnet router or app connector; this grant targets the VPS node directly, not a subnet behind it |
   | App / Capability | none/unset | Application-layer capability grants are for Tailscale SSH check mode, Funnel, or app connectors — this platform uses none of them (`--ssh=false` in step 2, no Funnel, no app connector), so a plain network-layer grant is sufficient |

5. **Verify** from an authorized tailnet client:

   ```bash
   ssh <OPERATOR_USER>@<VPS_TAILSCALE_IP_OR_MAGICDNS_NAME>
   ```

   Expect a successful, password-free login — this is the tailnet SSH
   session required by checkpoint 4 in
   [3](#3-checkpoints-before-restricting-access).

6. **Verify the negative case** from the VPS itself: attempt to reach an
   operator device's Tailscale IP and confirm it is denied by the ACL:

   ```bash
   nc -zv -w5 <OPERATOR_DEVICE_TAILSCALE_IP> 22
   ```

   Expect a timeout or connection refused, not a successful connection.

## 3. Checkpoints before restricting access

SSH and firewall restrictions in [4](#4-host-firewall) are applied **only**
after every checkpoint below passes, in order, without closing the original
Lish session:

1. **Retained session**: the original Lish console session from
   [1](#1-lish-bootstrap-sequence) stays open and unused as a fallback
   throughout the remaining checkpoints.
2. **Second Lish session**: open a **second** Lish console session and log
   in as `<OPERATOR_USER>`, confirming the account and password (or console
   key setup) work independent of the first session.
3. **Verified sudo**: in that second session, confirm sudo works:

   ```bash
   sudo whoami   # must print: root
   ```

4. **Verified Tailscale SSH**: the tailnet SSH session opened in
   [2](#2-tailscale-installation-and-access-policy), step 5, succeeded —
   this is the **first and only** SSH session for this host, since no
   public SSH rule was ever created.
5. **Provider console remains available**: confirm Lish/Glish is still
   reachable from Cloud Manager (already checked in [Linode foundation:
   Linode prerequisites](201-linode-foundation.md#1-linode-prerequisites),
   re-verify here since it is the ultimate recovery path once the host
   firewall in [4](#4-host-firewall) is applied).

Only after all five checkpoints pass may [4](#4-host-firewall)'s rule set be
applied. If any checkpoint fails, stop, keep the original Lish session open,
and fix the failure using that session before retrying.

## 4. Host firewall

Configure `ufw` (or `nftables`, if preferred) on the host, layered
underneath the Linode Cloud Firewall from [Linode
foundation](201-linode-foundation.md#2-default-deny-linode-cloud-firewall):

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow in on tailscale0 to any port 22 proto tcp
sudo ufw allow in on tailscale0 to any port 6443 proto tcp
sudo ufw allow 443/tcp
sudo ufw enable
```

Verify the rule set, including both address families:

```bash
sudo ufw status verbose
```

Expect `22/tcp` and `6443/tcp` restricted to `Anywhere on tailscale0` (and
`Anywhere (v6) on tailscale0`), and `443/tcp` listed as `ALLOW IN` with no
interface restriction, for both `Anywhere` and `Anywhere (v6)`.

Rules:

- **SSH (22)** and the **Kubernetes API (6443)** are allowed only on the
  `tailscale0` interface, for both IPv4 and IPv6 — never from the public
  interface. `ufw` applies a rule to both address families by default
  unless an address is specified, so no extra IPv6-specific rule is needed;
  the verification above confirms both variants exist.
- **HTTPS (443)** is allowed publicly at the host level because the
  provider firewall already restricts its source to Cloudflare ranges (once
  [Cloudflare edge](302-cloudflare-edge.md) adds that provider-level rule);
  the host does not duplicate an IP allowlist that would need independent
  upkeep, but Traefik itself only serves configured hostnames.
- **Do not** open the Flannel VXLAN port (UDP 8472) or any other K3s overlay
  port publicly; K3s's default networking only requires these between
  cluster nodes, and this is a single-node cluster with no other nodes to
  reach it from.
- **Do not** open TCP 6443 or 22 on the public interface under any
  circumstance in the steady state, including temporarily — use Tailscale
  or the provider console instead.

There is no temporary Linode Cloud Firewall SSH rule to remove at this
point — [Linode foundation](201-linode-foundation.md#2-default-deny-linode-cloud-firewall)
never created one. Continue to [Cloudflare edge](302-cloudflare-edge.md) to
configure public ingress, then [Hardening, part
2](303-hardening-baseline.md) to finish the host baseline.
