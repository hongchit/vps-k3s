## Why

[Hardening, part 1](../../../docs/301-hardening-bootstrap.md#2-tailscale-installation-and-access-policy)
installs Tailscale with `curl -fsSL https://tailscale.com/install.sh | sh`.
That script works, but it hides its own mechanism: on Ubuntu it silently
sets up Tailscale's APT repository and GPG key, then calls `apt` — the
operator never sees or reviews those steps, and future maintenance
(checking for or applying a Tailscale update) has no documented command in
this repo, unlike Helm and Ubuntu's own packages. Making the same apt setup
explicit gives the operator a reviewable, git-documented install step and
puts Tailscale on the same `apt-cache policy`/`apt upgrade` maintenance
footing as every other host package — mirroring the change just made for
Helm in the sibling `document-helm-cli-install` change.

## What Changes

- Replace the `curl | sh` Tailscale install step in
  `docs/301-hardening-bootstrap.md` section 2 with Tailscale's official
  explicit APT method: fetch the GPG keyring and repository list scoped to
  the host's Ubuntu codename from `pkgs.tailscale.com/stable/ubuntu/`,
  install them into `/usr/share/keyrings/` and
  `/etc/apt/sources.list.d/` respectively, then
  `apt-get update && apt-get install tailscale`.
- Introduce an explicit `<UBUNTU_CODENAME>` placeholder (recorded today as
  `resolute` for Ubuntu 26.04 LTS, confirmed present in Tailscale's
  per-codename package listing at proposal time), consistent with this
  project's existing placeholder convention.
- Document the fallback path for a future Ubuntu LTS release whose codename
  is not yet listed at `pkgs.tailscale.com/stable/ubuntu/` at the time an
  operator provisions a host: fall back to the `curl | sh` installer for
  that one host, and note it as a known temporary gap rather than a
  reason to block bootstrap.
- Keep every other part of section 2 unchanged: the `tailscale up
  --ssh=false --advertise-tags=tag:vps` invocation, the ACL/tag setup, and
  the verification/negative-case checks are unaffected — only how the
  `tailscale` binary itself gets onto the host changes.

## Capabilities

### New Capabilities

- `tailscale-apt-install`: explicit, reviewable APT-based installation of
  the Tailscale client on the VPS host, including the codename placeholder,
  its verification, and the fallback path for an unlisted codename.

### Modified Capabilities

(none — no existing `openspec/specs/` capability governs this)

## Impact

- **Documentation**: `docs/301-hardening-bootstrap.md` section 2, step 2
  (the install command block and its surrounding text).
  `docs/801-references.md` gains a citation for Tailscale's package
  repository documentation, matching the citation added for Helm in the
  sibling change.
- **Host system**: adds Tailscale's APT repository entry and GPG keyring
  file to the VPS, in place of whatever `install.sh` would have configured
  — functionally equivalent end state (the `tailscale` package, from the
  same upstream repository), just reached through documented, reviewable
  commands instead of a script.
- **Out of scope**: the ACL policy, tagging, `tailscale up` flags, and the
  directional grant defined later in section 2 are untouched. This change
  does not affect [Cloudflare edge](../../../docs/302-cloudflare-edge.md)
  or the `sync-cloudflare-ips-ufw` change, which is unrelated to how
  Tailscale itself is installed.
