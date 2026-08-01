## 1. Refresh script

- [ ] 1.1 Add `scripts/update-cloudflare-ufw.sh`: fetches
      `https://www.cloudflare.com/ips-v4` and `.../ips-v6`, validates each
      line is a well-formed IPv4/IPv6 CIDR and the response is non-empty,
      and exits non-zero without modifying `ufw` on any fetch or validation
      failure. Include a header comment attributing the rule-management
      approach to [drvy/ufw-cloudflare](https://github.com/drvy/ufw-cloudflare)
      (MIT licensed) as a design reference.
- [ ] 1.2 Implement the idempotent, scoped rule replacement adapted from
      that reference: delete only previously-added rules tagged with a
      fixed comment (e.g. `cloudflare-ufw-sync`, independent of port), then
      re-add one `ufw allow from <range> to any port <ports> proto tcp`
      rule per current Cloudflare range, for both address families.
- [ ] 1.3 Make the managed port set configurable (e.g. a `PORTS=` variable
      near the top of the script, or a `--ports` flag), defaulting to `443`
      only. Document how an operator adds `80` later without editing the
      script's logic.
- [ ] 1.4 Add a `--purge` flag (mirroring the reference project) that
      removes all `cloudflare-ufw-sync`-tagged rules, and a way to purge
      without re-adding, for manual recovery.
- [ ] 1.5 Add structured log output (to stdout/stderr, captured by
      `systemd`/`journalctl`) covering: ranges fetched, configured ports,
      rules added/removed, and any failure reason.
- [ ] 1.6 Confirm the script never invokes `ssh`, `scp`, `sftp`, `rsync`,
      `tailscale`, `kubectl`, `helm`, or `linode-cli` (it must only call
      `curl`/`ufw` locally on the host) so it stays consistent with this
      repo's existing prohibition on remote execution from tracked scripts.
- [ ] 1.7 Add a test/check step confirming the `tailscale0`-scoped `22/tcp`
      and `6443/tcp` rules are present and unchanged before and after the
      script runs (add, purge, and port-change cases).
- [ ] 1.8 Run `shellcheck` and `shfmt -d -i 2 -ci` against the new script
      locally and confirm `scripts/validate.sh` picks it up via its existing
      `find .devcontainer scripts -type f -name '*.sh'` glob (no change to
      `validate.sh` itself should be required).

## 2. Systemd service and timer

- [ ] 2.1 Draft the `update-cloudflare-ufw.service` unit (Type=oneshot,
      `ExecStart=/usr/local/sbin/update-cloudflare-ufw.sh`) as a documented
      code block for the operator to install.
- [ ] 2.2 Draft the `update-cloudflare-ufw.timer` unit: daily interval with
      `RandomizedDelaySec=` (matching the existing `apt-daily-upgrade.timer`
      posture of avoiding a fixed clock time) and `Persistent=true` so a
      missed run (e.g. host was off) still fires shortly after boot.
- [ ] 2.3 Document the install steps: place the script at
      `/usr/local/sbin/update-cloudflare-ufw.sh`, set `0755` root-owned
      permissions, install the unit files to `/etc/systemd/system/`, then
      `systemctl daemon-reload`, `enable --now` the timer.
- [ ] 2.4 Document an initial manual run
      (`sudo /usr/local/sbin/update-cloudflare-ufw.sh`) to seed the first
      Cloudflare-sourced rule set before relying on the timer.

## 3. No-git deployment

- [ ] 3.1 Document the primary deployment method: `scp`/`rsync` just
      `scripts/update-cloudflare-ufw.sh` from the operator's own machine
      (which already has this repo cloned) to the host over the
      already-established Tailscale SSH path, then `sudo install -m 0755`
      it into place — no `git` or repo clone needed on the host.
- [ ] 3.2 Document the fallback deployment method: paste the script's
      contents via a `sudo tee /usr/local/sbin/update-cloudflare-ufw.sh
      <<'EOF' ... EOF` heredoc inside an interactive Tailscale SSH or Lish
      session, for cases where `scp` isn't available (e.g. Lish-only
      recovery).
- [ ] 3.3 Document the update/re-deploy path (how an operator picks up a
      future change to the script) using the same two methods, and note
      that the systemd units do not need reinstalling unless their content
      changed.

## 4. Provider firewall change

- [ ] 4.1 Update `docs/201-linode-foundation.md`'s firewall rule table so
      each configured public web port's row shows an unrestricted source,
      and remove/redirect the "Firewall source-range review and recovery"
      section's dependency on manual `linode-cli` range diffing.
- [ ] 4.2 Document the widening step itself
      (`linode-cli firewalls rules-update` or dashboard equivalent) with its
      verification (`linode-cli firewalls rules-list <FIREWALL_ID>` shows
      each configured port open, every other port still denied).

## 5. Host firewall documentation

- [ ] 5.1 Rewrite `docs/301-hardening-bootstrap.md` section 4 ("Host
      firewall"): replace the unrestricted `sudo ufw allow 443/tcp` step
      with the deployment (section 3) and script/service/timer install
      sequence (section 2), and state the new rule ordering rationale (host
      rule live before provider rule widens, per the design's Migration
      Plan).
- [ ] 5.2 Update the `ufw status verbose` verification step's expected
      output to show the tagged Cloudflare-sourced rules for each configured
      port (IPv4 and IPv6) instead of an unrestricted `ALLOW IN`, and
      document how the expected output differs once `80/tcp` is enabled.
- [ ] 5.3 Add a recovery subsection: how to disable the timer, manually
      restore a known-good rule set (including via the script's `--purge`
      flag from task 1.4), and diagnose via
      `journalctl -u update-cloudflare-ufw` and
      `systemctl status update-cloudflare-ufw.timer`, using only Tailscale
      SSH or Lish/Glish.

## 6. Cross-document consistency

- [ ] 6.1 Update `docs/302-cloudflare-edge.md`'s "Attach the TCP 443
      firewall rule" section and "Firewall source-range review and
      recovery" section to reflect that the provider rule(s) are now
      unrestricted and the recurring review/update responsibility has moved
      to the host script — link forward to
      `301-hardening-bootstrap.md#4-host-firewall` instead of describing a
      manual provider-side diff.
- [ ] 6.2 Update `docs/101-architecture.md`'s "Trust and traffic boundary"
      section so it accurately states the host firewall, not the provider
      firewall, enforces the Cloudflare-only restriction, on whichever
      ports are currently configured.
- [ ] 6.3 Update `docs/roadmap.md` Phase 1 and Phase 2 bullet points to
      match the new enforcement point.
- [ ] 6.4 Re-read `docs/601-maintenance.md` to confirm whether the new
      timer belongs in its "automated maintenance paths" inventory, and add
      a short cross-reference if so.

## 7. Verification

- [ ] 7.1 Run `scripts/validate.sh` and confirm it passes with the new
      script and doc edits in place.
- [ ] 7.2 Walk through `docs/302-cloudflare-edge.md`'s "Verifying the edge
      boundary" checks against the new design (mentally or on a real host,
      per this repo's environment constraints) and confirm every expected
      pass/fail outcome still holds with the restriction now enforced at
      the host instead of the provider, for both the default (`443`-only)
      and the `80`-enabled port configurations.
