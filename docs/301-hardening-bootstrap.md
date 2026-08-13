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
- **HTTPS (443)** is allowed publicly at the host level as this bootstrap
  sequence's initial rule, with no source restriction yet. [Automated
  Cloudflare-only and designated-IP
  restriction](#automated-cloudflare-only-and-designated-ip-restriction)
  below replaces this broad rule with a narrow, source-restricted one —
  install it before considering the host firewall complete.
- **Do not** open the Flannel VXLAN port (UDP 8472) or any other K3s overlay
  port publicly; K3s's default networking only requires these between
  cluster nodes, and this is a single-node cluster with no other nodes to
  reach it from.
- **Do not** open TCP 6443 or 22 on the public interface under any
  circumstance in the steady state, including temporarily — use Tailscale
  or the provider console instead.

### Automated Cloudflare-only and designated-IP restriction

The `sudo ufw allow 443/tcp` rule above admits any source. This subsection
installs a host-resident script that narrows `443/tcp` (and any other
configured port) to Cloudflare's current published IP ranges plus a small,
operator-maintained allowlist of "designated" static IPs — for example the
operator's own home/office address, for direct access that bypasses
Cloudflare's proxy — and keeps that restriction current on an unattended
daily schedule. This is a human-run installation procedure; no script or
automation in this repository performs any step of it remotely, consistent
with every other section in this documentation set. It restricts only the
host `ufw` firewall — it does not touch, and makes no assumption about,
the Linode Cloud Firewall.

**1. Deploy the script and its configuration template** to the host, over
the already-established Tailscale SSH path, with no `git` or repository
clone required on the host:

```bash
scp scripts/update-cloudflare-ufw.sh scripts/update-cloudflare-ufw.default.example \
  <OPERATOR_USER>@<VPS_TAILSCALE_IP_OR_MAGICDNS_NAME>:/tmp/
```

or, if `scp` isn't convenient (for example, a Lish-only recovery session),
paste each file's contents directly:

```bash
sudo tee /usr/local/sbin/update-cloudflare-ufw.sh <<'EOF' >/dev/null
# ...paste the contents of scripts/update-cloudflare-ufw.sh here...
EOF
```

Then, on the host, install the script and create the real configuration
file from the template (never commit the populated configuration file —
see [Secrets and private information](secrets.md)):

```bash
sudo install -m 0755 /tmp/update-cloudflare-ufw.sh /usr/local/sbin/update-cloudflare-ufw.sh
sudo install -m 0644 /tmp/update-cloudflare-ufw.default.example /etc/default/update-cloudflare-ufw
sudo "${EDITOR:-nano}" /etc/default/update-cloudflare-ufw   # set PORTS and any DESIGNATED_IPS
```

To pick up a future change to the script or template, repeat this same
deployment step and re-run `install`; the systemd units below and the
configuration file do not need reinstalling unless their own content
changed.

**2. Install the `systemd` service and timer**:

```bash
sudo tee /etc/systemd/system/update-cloudflare-ufw.service <<'EOF' >/dev/null
[Unit]
Description=Refresh Cloudflare and designated-IP ufw allow rules

[Service]
Type=oneshot
EnvironmentFile=-/etc/default/update-cloudflare-ufw
ExecStart=/usr/local/sbin/update-cloudflare-ufw.sh
EOF

sudo tee /etc/systemd/system/update-cloudflare-ufw.timer <<'EOF' >/dev/null
[Unit]
Description=Daily refresh of Cloudflare and designated-IP ufw allow rules

[Timer]
OnCalendar=daily
RandomizedDelaySec=1h
Persistent=true

[Install]
WantedBy=timers.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now update-cloudflare-ufw.timer
```

`EnvironmentFile=-/etc/default/update-cloudflare-ufw` (note the leading
`-`) means a missing configuration file does not fail the unit — the
script falls back to `443/tcp` only with no designated IPs. `Persistent=true`
means a run missed while the host was off still fires shortly after boot,
matching this host's existing `apt-daily-upgrade.timer` posture.

**3. Seed the first rule set** with an initial manual run, then verify the
tagged rules are present — at this point they coexist with the original
broad rule from step 4 above, so public HTTPS access is uninterrupted:

```bash
sudo /usr/local/sbin/update-cloudflare-ufw.sh
sudo ufw status numbered
```

Expect one `ALLOW IN` entry per Cloudflare range (and per configured
designated IP) on each configured port, each tagged
`# cloudflare-ufw-sync:cf` or `# cloudflare-ufw-sync:designated` in the
listing, for both IPv4 and IPv6.

**4. Remove the original unrestricted rule.** Only once step 3's tagged
rules are confirmed present, find and delete the broad `443/tcp` rule
added earlier in this section:

```bash
sudo ufw status numbered   # note the rule number for "443/tcp ALLOW IN Anywhere" (and its (v6) counterpart)
sudo ufw delete <RULE_NUMBER>
```

This step cannot be automated by the script itself: the script only ever
manages rules carrying its own comment tag, and the original rule was
added by hand with no tag, so recognizing and deleting it would require
the script to reason about rules it doesn't own. Doing this by hand,
after the tagged rules already exist, means there is no window where
`443/tcp` has no matching Cloudflare-sourced allow rule at all.

**5. Re-verify** the full rule set:

```bash
sudo ufw status verbose
```

Expect `22/tcp` and `6443/tcp` still restricted to `tailscale0` as before,
no unrestricted `443/tcp ALLOW IN Anywhere` entry, and the tagged
Cloudflare/designated-IP rules from step 3 present for every configured
port. If `80/tcp` was added to `PORTS`, expect the same tagged pattern
repeated for `80/tcp`.

**Recovery**: if a refresh (automated or manual) leaves the host with an
incorrect rule set that breaks public HTTPS access:

```bash
sudo systemctl disable --now update-cloudflare-ufw.timer   # stop further automated runs
sudo /usr/local/sbin/update-cloudflare-ufw.sh --purge      # remove all cloudflare-ufw-sync-tagged rules
sudo ufw allow 443/tcp                                     # temporary broad rule to restore access
```

then diagnose using `journalctl -u update-cloudflare-ufw` (run outcome and
failure reason) and `systemctl status update-cloudflare-ufw.timer` (next
scheduled run), fix the underlying issue (for example, a malformed entry
in `DESIGNATED_IPS`), re-run the script manually, and once its tagged
rules are confirmed present, remove the temporary broad rule again per
step 4. This recovery path uses only Tailscale SSH or the Lish/Glish
console — never a public inbound rule beyond the temporary broad `443/tcp`
allow used while diagnosing.

**This mechanism does not restrict traffic to K3s `LoadBalancer`-type
Services.** K3s's bundled Traefik `Service` (`traefik`, in `kube-system`)
is `type: LoadBalancer`, and K3s's own ServiceLB implements that type with
forwarding rules that bypass `ufw`'s filtering entirely — the steps above
correctly restrict `443/tcp` at the host firewall, but a client can still
reach Traefik directly through ServiceLB's own forwarding path, unfiltered
by any of the rules above. This `ufw`-based mechanism remains the correct,
documented control for any future host-bound service that is *not*
fronted by K3s's ServiceLB (a `hostPort`, a `NodePort`, or any listener
outside Kubernetes entirely) — but for Traefik specifically, see
[Restricting the K3s LoadBalancer to Cloudflare and designated
IPs](#restricting-the-k3s-loadbalancer-to-cloudflare-and-designated-ips)
below.

### Restricting the K3s LoadBalancer to Cloudflare and designated IPs

K3s's ServiceLB honors Kubernetes' native `spec.loadBalancerSourceRanges`
field on a `LoadBalancer` `Service` when generating its forwarding rules —
unlike `ufw`, this is a restriction ServiceLB itself enforces, so it
closes the gap described above. This subsection installs a second,
independent script that keeps that field on the `traefik` `Service`
current with Cloudflare's published ranges plus the same designated-IP
allowlist used above, applied unattended via a daily `systemd` timer. This
is the first unattended automation in this documentation set that mutates
live Kubernetes cluster state — every other `kubectl` command elsewhere in
this repository's docs is an explicit, human-run step. The blast radius is
narrow (one field, one `Service`), the generator never touches the cluster
itself, and recovery uses the same Tailscale SSH / Lish path as everything
else here.

**1. Deploy the script** to the host, the same way as
`update-cloudflare-ufw.sh` above:

```bash
scp scripts/update-k3s-lb-source-ranges.sh \
  <OPERATOR_USER>@<VPS_TAILSCALE_IP_OR_MAGICDNS_NAME>:/tmp/
```

or paste its contents directly in a Tailscale SSH or Lish session if `scp`
isn't convenient:

```bash
sudo tee /usr/local/sbin/update-k3s-lb-source-ranges.sh <<'EOF' >/dev/null
# ...paste the contents of scripts/update-k3s-lb-source-ranges.sh here...
EOF
```

Then install it and create its state directory:

```bash
sudo install -m 0755 /tmp/update-k3s-lb-source-ranges.sh /usr/local/sbin/update-k3s-lb-source-ranges.sh
sudo mkdir -p /var/lib/update-k3s-lb-source-ranges
```

No new configuration file is needed — this script reads `DESIGNATED_IPS`
from the same `/etc/default/update-cloudflare-ufw` file created above. If
you want an additional IP allowed through to Traefik specifically without
allowing it everywhere `update-cloudflare-ufw.sh` also applies to, treat
that as a separate decision outside the scope of this shared file, rather
than editing either script.

**2. Run it once manually and apply the first patch by hand**, so the
mechanism is observed working under direct control before any timer is
enabled:

```bash
sudo /usr/local/sbin/update-k3s-lb-source-ranges.sh
echo "exit code: $?"   # expect 2 on a first run (no prior cache, so always "changed")
```

Exit code `2` means a patch is ready at
`/var/lib/update-k3s-lb-source-ranges/patch.json`. Apply it — this is the
one `kubectl` command in this whole procedure that is not `systemd`-owned,
run here deliberately by hand first:

```bash
sudo k3s kubectl patch svc traefik -n kube-system --type merge \
  -p "$(cat /var/lib/update-k3s-lb-source-ranges/patch.json)"
sudo k3s kubectl get svc traefik -n kube-system \
  -o jsonpath='{.spec.loadBalancerSourceRanges}'
```

Expect the second command to print the same range list logged by the
script.

**3. Install the `systemd` service and timer.** The service's `ExecStart`
is a short shell pipeline: run the generator, and apply the patch only
when its exit code is `2` — never on `0` (nothing changed) or any other
non-zero (failure):

```bash
sudo tee /etc/systemd/system/update-k3s-lb-source-ranges.service <<'EOF' >/dev/null
[Unit]
Description=Refresh traefik loadBalancerSourceRanges from Cloudflare and designated IPs

[Service]
Type=oneshot
ExecStart=/bin/bash -c '\
  /usr/local/sbin/update-k3s-lb-source-ranges.sh; rc=$?; \
  if [ "$rc" -eq 2 ]; then \
    /usr/local/bin/k3s kubectl patch svc traefik -n kube-system --type merge \
      -p "$(cat /var/lib/update-k3s-lb-source-ranges/patch.json)"; \
  elif [ "$rc" -ne 0 ]; then \
    exit "$rc"; \
  fi'
EOF

sudo tee /etc/systemd/system/update-k3s-lb-source-ranges.timer <<'EOF' >/dev/null
[Unit]
Description=Daily refresh of traefik loadBalancerSourceRanges

[Timer]
OnCalendar=daily
RandomizedDelaySec=1h
Persistent=true

[Install]
WantedBy=timers.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now update-k3s-lb-source-ranges.timer
```

**4. Verify the gap is actually closed** — repeat [Cloudflare edge
§3](302-cloudflare-edge.md#3-verifying-the-edge-boundary)'s
direct-origin-should-fail check. Before this section, that check failed to
fail (ServiceLB let it through anyway); it should now genuinely fail:

```bash
curl -sSI --resolve "<PORTFOLIO_HOSTNAME>:443:<LINODE_PUBLIC_IPV4>" https://<PORTFOLIO_HOSTNAME>/ --max-time 5
```

Expect connection refused/timeout, the same as the existing check —
confirm Cloudflare-proxied access still succeeds, and, if a designated IP
is configured, confirm a request sourced from that address succeeds
directly against the origin IP.

**Changing the allowlist**: the only manual change this mechanism ever
needs — adding or removing a custom IP/CIDR — is made by editing
`DESIGNATED_IPS` in `/etc/default/update-cloudflare-ufw` (shared with
`update-cloudflare-ufw.sh` above), then either waiting for the next
scheduled run or re-running `update-k3s-lb-source-ranges.sh` manually and
applying its patch as in step 2. **Do not** `kubectl edit` or otherwise
directly patch the `traefik` `Service`'s `loadBalancerSourceRanges` as a
normal way to make a change — the script's local cache
(`/var/lib/update-k3s-lb-source-ranges/current-ranges.txt`) has no way to
observe a direct edit, so the next scheduled run would see "no change"
against its own cache and leave a direct edit in place without folding it
into the managed list.

**Recovering from a direct edit anyway**: if the `Service` was changed
out-of-band despite the guidance above (or you simply want to force a full
recompute), clear the cache so the next run treats its freshly computed
list as changed and reapplies it:

```bash
sudo rm -f /var/lib/update-k3s-lb-source-ranges/current-ranges.txt
sudo /usr/local/sbin/update-k3s-lb-source-ranges.sh   # expect exit code 2
sudo k3s kubectl patch svc traefik -n kube-system --type merge \
  -p "$(cat /var/lib/update-k3s-lb-source-ranges/patch.json)"
```

**Rollback**: disable the timer and either clear the restriction entirely
or restore a specific known-good list, both as explicit, deliberate steps:

```bash
sudo systemctl disable --now update-k3s-lb-source-ranges.timer
sudo k3s kubectl patch svc traefik -n kube-system --type merge \
  -p '{"spec":{"loadBalancerSourceRanges":null}}'   # restores fully open access
```

This uses only Tailscale SSH or the Lish/Glish console, matching every
other recovery procedure in this repository.

**IPv6 note**: the generated list includes Cloudflare's IPv6 ranges
alongside IPv4, but whether K3s's default (likely single-stack) Service
networking actually enforces those entries against IPv6 traffic reaching
the node has not been verified as part of this procedure. Test IPv6
reachability specifically (`curl -6` from outside the tailnet, and from
outside Cloudflare's ranges) after completing step 4, rather than assuming
it behaves the same as the verified IPv4 case.

There is no temporary Linode Cloud Firewall SSH rule to remove at this
point — [Linode foundation](201-linode-foundation.md#2-default-deny-linode-cloud-firewall)
never created one. Continue to [Cloudflare edge](302-cloudflare-edge.md) to
configure public ingress, then [Hardening, part
2](303-hardening-baseline.md) to finish the host baseline.
