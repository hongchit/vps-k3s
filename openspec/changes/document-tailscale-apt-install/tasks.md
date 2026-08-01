## 1. Explicit APT installation step

- [ ] 1.1 Replace the `curl -fsSL https://tailscale.com/install.sh | sh`
      line in `docs/301-hardening-bootstrap.md` section 2, step 2 with the
      explicit sequence: download the GPG key from
      `https://pkgs.tailscale.com/stable/ubuntu/<UBUNTU_CODENAME>.noarmor.gpg`
      into `/usr/share/keyrings/tailscale-archive-keyring.gpg`; download the
      repo list from
      `https://pkgs.tailscale.com/stable/ubuntu/<UBUNTU_CODENAME>.tailscale-keyring.list`
      into `/etc/apt/sources.list.d/tailscale.list`; `sudo apt-get update`;
      `sudo apt-get install tailscale`.
- [ ] 1.2 Add a short note above the command block: how to obtain
      `<UBUNTU_CODENAME>` (`lsb_release -cs`), and record today's confirmed
      value (`resolute`) for Ubuntu 26.04 LTS as the example.
- [ ] 1.3 Keep `sudo tailscale up --ssh=false --advertise-tags=tag:vps` and
      everything after it in step 2 unchanged.

## 2. Maintenance documentation

- [ ] 2.1 Add a short note (near the install step, or in a "keeping
      Tailscale current" aside) documenting `apt-cache policy tailscale`
      to check for updates and `apt-get install tailscale` (unversioned,
      or pinned like Helm's `tailscale=<version>` if the operator wants an
      explicit pin) to apply one, matching the maintenance-parity goal.

## 3. Fallback documentation

- [ ] 3.1 Add a fallback note: if `<UBUNTU_CODENAME>` is not yet present at
      `https://pkgs.tailscale.com/stable/ubuntu/`, use
      `curl -fsSL https://tailscale.com/install.sh | sh` for that host
      instead, and switch to the explicit apt method later once the
      codename is listed.

## 4. Cross-document consistency

- [ ] 4.1 Add a citation for Tailscale's package repository documentation
      (`https://pkgs.tailscale.com/`) to `docs/801-references.md`, matching
      the citation style used for Helm's install docs.
- [ ] 4.2 Re-read `docs/301-hardening-bootstrap.md` section 2 top to bottom
      to confirm no other step assumes `install.sh`'s specific behavior
      (e.g. any implicit systemd unit naming or version-check output the
      script prints that a step later relies on).

## 5. Verification

- [ ] 5.1 Run `scripts/validate.sh` and confirm it passes with the doc
      edits in place.
- [ ] 5.2 Walk through section 2 and section 3 (the checkpoint sequence) in
      order and confirm the safety rule — never proceed past a step whose
      verification fails — still holds with the new install commands
      substituted in.
