## 1. Refresh script

- [x] 1.1 Add `scripts/update-cloudflare-ufw.sh`: sources
      `/etc/default/update-cloudflare-ufw` (if present) for `PORTS` and
      `DESIGNATED_IPS`, falling back to `PORTS="443"` and
      `DESIGNATED_IPS=""` if the file is absent; fetches
      `https://www.cloudflare.com/ips-v4` and `.../ips-v6`, validates each
      line is a well-formed IPv4/IPv6 CIDR and the response is non-empty,
      and exits non-zero without modifying the Cloudflare-sourced `ufw`
      rules on any fetch or validation failure. Include a header comment
      attributing the rule-management approach to
      [drvy/ufw-cloudflare](https://github.com/drvy/ufw-cloudflare) (MIT
      licensed) as a design reference.
- [x] 1.2 Implement the idempotent, scoped rule replacement adapted from
      that reference: delete only previously-added rules tagged with a
      fixed comment (e.g. `cloudflare-ufw-sync`, independent of port), then
      re-add one `ufw allow from <range> to any port <ports> proto tcp`
      rule per current Cloudflare range, for both address families.
- [x] 1.3 Make the managed port set configurable via `PORTS` in
      `/etc/default/update-cloudflare-ufw`, defaulting to `443` only.
      Document how an operator adds `80` later by editing that file, not
      the script.
- [x] 1.4 Validate each entry in `DESIGNATED_IPS` is a well-formed IPv4 or
      IPv6 CIDR (reject and exit non-zero on any malformed entry — do not
      silently skip or silently apply a bad one). For each valid entry,
      add a `ufw allow from <ip> to any port <ports> proto tcp comment
      <tag>` rule using the same tag family as the Cloudflare-sourced
      rules, so both are covered by one `--purge`. Recompute and apply
      designated-IP rules on every run — including runs where the
      Cloudflare fetch fails and its portion falls back to
      last-known-good — since designated IPs come from local config with
      no network dependency.
- [x] 1.5 Add a `--purge` flag (mirroring the reference project) that
      removes all `cloudflare-ufw-sync`-tagged rules (both Cloudflare-range
      and designated-IP rules), and a way to purge without re-adding, for
      manual recovery.
- [x] 1.6 Add structured log output (to stdout/stderr, captured by
      `systemd`/`journalctl`) covering: ranges fetched, configured ports,
      configured designated IPs, rules added/removed, and any failure
      reason.
- [x] 1.7 Confirm the script never invokes `ssh`, `scp`, `sftp`, `rsync`,
      `tailscale`, `kubectl`, `helm`, or `linode-cli` (it must only call
      `curl`/`ufw` locally on the host) so it stays consistent with this
      repo's existing prohibition on remote execution from tracked scripts.
- [x] 1.8 Add a test/check step confirming the `tailscale0`-scoped `22/tcp`
      and `6443/tcp` rules are present and unchanged before and after the
      script runs (add, purge, port-change, and designated-IP-change
      cases).

      DONE via construction + documentation, not an automated test
      harness: this repo has no test runner for shell scripts (only
      shellcheck/shfmt static checks, run in task 1.9) and no live `ufw`
      to execute against in this environment. Safety is structural — the
      script only ever touches rules carrying its own `cloudflare-ufw-sync`
      comment tag (see `delete_tagged_rules`/`add_rules` in the script),
      so it cannot address the untagged `tailscale0` rules by construction.
      The operator-facing check is documented in `301-hardening-bootstrap.md`
      step 3/5 (`sudo ufw status verbose` after each run, expecting
      `22/tcp`/`6443/tcp` unchanged).
- [x] 1.9 Run `shellcheck` and `shfmt -d -i 2 -ci` against the new script
      locally and confirm `scripts/validate.sh` picks it up via its
      existing `find .devcontainer scripts -type f -name '*.sh'` glob (no
      change to `validate.sh` itself should be required).

## 2. Configuration file template

- [x] 2.1 Add `scripts/update-cloudflare-ufw.default.example`: a tracked
      template for `/etc/default/update-cloudflare-ufw`, with `PORTS="443"`
      and a commented `DESIGNATED_IPS=""` placeholder showing an RFC 5737
      documentation-range example (e.g.
      `# DESIGNATED_IPS="203.0.113.10/32"`), matching this repo's existing
      `.env.example` placeholder-IP convention.
- [x] 2.2 Confirm no real IP address is ever written into this repository
      by this change: the real `/etc/default/update-cloudflare-ufw` file
      is host-only and never created under this repository's working
      tree, so no `.gitignore` entry is needed (unlike `.env`, which can
      legitimately exist inside the repo directory).

## 3. Systemd service and timer

- [x] 3.1 Draft the `update-cloudflare-ufw.service` unit (Type=oneshot,
      `EnvironmentFile=-/etc/default/update-cloudflare-ufw`,
      `ExecStart=/usr/local/sbin/update-cloudflare-ufw.sh`) as a documented
      code block for the operator to install. Note that the leading `-` on
      `EnvironmentFile=` means a missing file doesn't fail the unit — the
      script's own fallback defaults (task 1.1) still apply.
- [x] 3.2 Draft the `update-cloudflare-ufw.timer` unit: daily interval with
      `RandomizedDelaySec=` (matching the existing `apt-daily-upgrade.timer`
      posture of avoiding a fixed clock time) and `Persistent=true` so a
      missed run (e.g. host was off) still fires shortly after boot.
- [x] 3.3 Document the install steps: place the script at
      `/usr/local/sbin/update-cloudflare-ufw.sh` (`0755`, root-owned);
      create `/etc/default/update-cloudflare-ufw` from the tracked
      template (task 2.1), editing in any designated IPs (`0644`,
      root-owned); install the unit files to `/etc/systemd/system/`, then
      `systemctl daemon-reload`, `enable --now` the timer.
- [x] 3.4 Document an initial manual run
      (`sudo /usr/local/sbin/update-cloudflare-ufw.sh`) to seed the first
      rule set before relying on the timer.

## 4. No-git deployment

- [x] 4.1 Document the primary deployment method: `scp`/`rsync` both
      `scripts/update-cloudflare-ufw.sh` and
      `scripts/update-cloudflare-ufw.default.example` from the operator's
      own machine (which already has this repo cloned) to the host over
      the already-established Tailscale SSH path, then `sudo install`
      each into place (script to `/usr/local/sbin/`, template renamed to
      `/etc/default/update-cloudflare-ufw` and edited in place) — no `git`
      or repo clone needed on the host.
- [x] 4.2 Document the fallback deployment method: paste the script's
      contents via a `sudo tee /usr/local/sbin/update-cloudflare-ufw.sh
      <<'EOF' ... EOF` heredoc inside an interactive Tailscale SSH or Lish
      session, for cases where `scp` isn't available (e.g. Lish-only
      recovery); the configuration file can be created the same way or
      edited directly with an on-host editor since it's short.
- [x] 4.3 Document the update/re-deploy path (how an operator picks up a
      future change to the script) using the same two methods, and note
      that the systemd units and the configuration file do not need
      reinstalling unless their content changed.

## 5. Host firewall documentation

- [x] 5.1 Extend `docs/301-hardening-bootstrap.md` section 4 ("Host
      firewall"): after the existing `sudo ufw allow 443/tcp` baseline
      step, add the script/config-file/service/timer install sequence
      (sections 2-4 above) as an additional, automated Cloudflare-and-
      designated-IP restriction layered on top of that baseline rule — not
      a replacement for it.

      CORRECTED during implementation: "layered on top, not a replacement"
      turned out to be firewall-semantics-wrong — `ufw`/`iptables` permit a
      packet if *any* `ALLOW` rule matches, so leaving the broad
      `443/tcp ALLOW IN Anywhere` rule in place would make the new
      Cloudflare/designated-IP-scoped rules restrict nothing. The new
      subsection instead documents removing that original rule as an
      explicit, human-run step *after* the tagged rules are confirmed
      present (no lockout window). `design.md`'s Decisions and Migration
      Plan were updated to match — see "The install procedure removes the
      pre-existing unrestricted `ufw allow 443/tcp` rule" decision.
- [x] 5.2 Update the `ufw status verbose` verification step to show the
      tagged Cloudflare-sourced and designated-IP rules for each configured
      port (IPv4 and IPv6), and document how the expected output differs
      once `80/tcp` or a designated IP is added.
- [x] 5.3 Add a recovery subsection: how to disable the timer, manually
      restore a known-good rule set (including via the script's `--purge`
      flag from task 1.5), and diagnose via
      `journalctl -u update-cloudflare-ufw` and
      `systemctl status update-cloudflare-ufw.timer`, using only Tailscale
      SSH or Lish/Glish.

## 6. Cross-document consistency

- [x] 6.1 Re-read `docs/101-architecture.md`'s "Trust and traffic boundary"
      section; confirm its existing "at both the provider and host
      firewalls" claim becomes accurate once this change ships (host side
      now real) and needs no edit — its wording about the provider layer
      is unaffected since this change makes no claim about the provider's
      state.
- [x] 6.2 Confirm `docs/201-linode-foundation.md` and
      `docs/302-cloudflare-edge.md` are NOT edited by this change — both
      remain exactly as documented today; the provider layer is out of
      scope.
- [x] 6.3 Re-read `docs/roadmap.md` Phase 1/2 bullets; confirm they still
      describe the provider-firewall step accurately (unchanged by this
      change), and add a one-line mention of the new host-side automated
      refresh if it improves discoverability.
- [x] 6.4 Re-read `docs/601-maintenance.md` to confirm whether the new
      timer belongs in its "automated maintenance paths" inventory, and add
      a short cross-reference if so.

## 7. Verification

- [x] 7.1 Run `scripts/validate.sh` and confirm it passes with the new
      script, config template, and doc edits in place.
- [x] 7.2 Walk through `docs/302-cloudflare-edge.md`'s "Verifying the edge
      boundary" checks (mentally, or on a real host, per this repo's
      environment constraints) and confirm every expected pass/fail
      outcome still holds with the host now also enforcing the
      restriction, for the default (`443`-only, no designated IPs) and an
      example `80`-enabled-plus-designated-IP configuration.
