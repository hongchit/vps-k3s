## 1. Provider foundation (`201-linode-foundation.md`)

- [x] 1.1 Create `docs/201-linode-foundation.md` from `docs/linode-cloudflare.md`
      sections 2.1–2.2 only (prerequisites, firewall attachment).
- [x] 1.2 Remove the temporary source-IP-restricted TCP 22 rule from the
      firewall table; the firewall is default-deny for SSH from creation,
      with no bootstrap SSH rule of any kind. Note that TCP 443 is added
      later, once `302-cloudflare-edge.md` is complete.
- [x] 1.3 Add IPv6 to the TCP 443 rule (Cloudflare's published IPv6 ranges
      alongside IPv4) and to its verification commands.
- [x] 1.4 Rewrite the opening paragraph and any "before host hardening"
      language to reflect that this file only covers instance creation and
      the firewall, and that Cloudflare configuration now lives in
      `302-cloudflare-edge.md`, after hardening.

## 2. Hardening, part 1 (`301-hardening-bootstrap.md`)

- [x] 2.1 Create `docs/301-hardening-bootstrap.md` from `docs/hardening.md`
      sections 3.1–3.4 (bootstrap, checkpoints, Tailscale, host firewall).
- [x] 2.2 Rewrite the bootstrap section so every step (patching, hostname,
      timezone, operator account, key install, service audit) is explicitly
      performed over the Lish console, with no reference to a bootstrap SSH
      session that depends on a public firewall rule.
- [x] 2.3 Reorder so Tailscale installation/tagging/ACL/verification
      immediately follows operator-account and key verification, and the
      checkpoints section (confirming Lish, operator account, sudo,
      Tailscale SSH — no temporary-SSH checkpoint) follows Tailscale, ending
      with the host firewall restriction as the file's last step.
- [x] 2.4 Remove the instruction to "remove the temporary bootstrap SSH rule
      from the Linode Cloud Firewall" from the host firewall step, since no
      such rule exists anymore in `201-linode-foundation.md`.
- [x] 2.5 Add the IPv6 line in the `/etc/hosts` example as a mandatory step
      (not optional/implicit), with its own verification command
      (`getent hosts <HOST_NAME>` or equivalent) and expected output.
- [x] 2.6 Note that `ufw` rules apply to both IPv4 and IPv6 by default and
      add an IPv6-specific verification command (`sudo ufw status verbose`
      showing the `(v6)` rule variants) with expected output.
- [x] 2.7 Audit every command block in this file and add an inline
      verification command with expected result immediately after any
      state-changing command that doesn't already have one.
- [x] 2.8 End the file with a short "what's next" pointer to
      `302-cloudflare-edge.md`.

## 3. Cloudflare edge (`302-cloudflare-edge.md`)

- [x] 3.1 Create `docs/302-cloudflare-edge.md` from `docs/linode-cloudflare.md`
      sections 2.3–2.5 (DNS/Origin CA, edge verification, firewall
      source-range review).
- [x] 3.2 Rewrite the opening paragraph to state this step runs only after
      `301-hardening-bootstrap.md` is complete and Tailscale SSH is
      verified — there is no temporary public SSH path to protect against
      during this step.
- [x] 3.3 Add `AAAA` records alongside `A` records in the DNS step, with an
      IPv6 verification command and expected result.
- [x] 3.4 Update the firewall source-range review to include the IPv6 range
      source (`https://www.cloudflare.com/ips-v6`) in the diff step.
- [x] 3.5 Update the edge-verification negative checks (direct-origin,
      SSH, Kubernetes API, Headlamp) to include IPv6 variants where
      applicable.

## 4. Hardening, part 2 (`303-hardening-baseline.md`)

- [x] 4.1 Create `docs/303-hardening-baseline.md` from `docs/hardening.md`
      sections 3.5–3.6 (AppArmor, logging, unattended updates, post-change
      and post-reboot verification).
- [x] 4.2 Rewrite the opening paragraph to state this step runs after
      `302-cloudflare-edge.md` and does not gate or depend on Cloudflare
      configuration.
- [x] 4.3 Audit every command block in this file and add an inline
      verification command with expected result immediately after any
      state-changing command that doesn't already have one.

## 5. Retire the old combined files and cross-check specs

- [x] 5.1 Delete `docs/linode-cloudflare.md` and `docs/hardening.md` once
      their content is fully split across the four files above (`git mv`
      one of the four as the "primary" move for each original file, so
      history is preserved for at least one successor, then remove the
      leftover original).
- [x] 5.2 Re-read `201-linode-foundation.md` and `302-cloudflare-edge.md`
      against the `linode-edge-foundation` spec delta in
      `openspec/changes/revise-bootstrap-workflow/specs/linode-edge-foundation/spec.md`
      and confirm every MODIFIED/ADDED requirement and scenario is satisfied.
- [x] 5.3 Re-read `301-hardening-bootstrap.md` and `303-hardening-baseline.md`
      against the `ubuntu-host-baseline` spec delta in
      `openspec/changes/revise-bootstrap-workflow/specs/ubuntu-host-baseline/spec.md`
      and confirm every MODIFIED/ADDED requirement and scenario is satisfied.

## 6. Renumber the remaining setup documents

- [x] 6.1 `git mv docs/architecture.md docs/101-architecture.md`.
- [x] 6.2 `git mv docs/k3s-setup.md docs/401-k3s-setup.md`.
- [x] 6.3 `git mv docs/administration.md docs/501-administration.md`.
- [x] 6.4 `git mv docs/maintenance.md docs/601-maintenance.md`.
- [x] 6.5 `git mv docs/workload-handoff.md docs/701-workload-handoff.md`.
- [x] 6.6 `git mv docs/references.md docs/801-references.md`.
- [x] 6.7 Leave `docs/roadmap.md` and `docs/secrets.md` unprefixed.
- [x] 6.8 Update `101-architecture.md`'s layer table to list all five
      `2xx`/`3xx` files under the existing "Provider and edge" and "Host"
      rows, and update the trust-boundary/execution-boundary prose for any
      stale reference to the old two-file structure or the removed
      temporary SSH rule.

## 7. Fix cross-references

- [x] 7.1 Grep every `docs/*.md` file for relative Markdown links (`.md)`
      and `.md#` patterns) and update each to the new filename.
- [x] 7.2 Update `README.md`'s "Project guide" list to the new ten-file set
      and run order.
- [x] 7.3 Update `scripts/validate.sh`'s required-file list to the new
      filenames.
- [x] 7.4 Grep the whole repository (`AGENTS.md`, `.devcontainer/`, any
      other tracked file) for the old filenames to confirm nothing was
      missed.

## 8. Verify

- [x] 8.1 Run `scripts/check-environment.sh` and `scripts/validate.sh`; fix
      any missing-file or broken-link failure.
- [x] 8.2 Run `openspec validate --all --strict --no-interactive` and fix
      any reported issue.
- [x] 8.3 Confirm no tracked file still references a temporary bootstrap SSH
      firewall rule.
- [x] 8.4 Read through the five rewritten/split files start to finish in
      their numbered order (`201` → `301` → `302` → `303`) and confirm the
      sequence reads correctly with no remaining forward references.
