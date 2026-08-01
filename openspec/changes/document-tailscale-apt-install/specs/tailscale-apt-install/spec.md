## ADDED Requirements

### Requirement: Explicit APT-based Tailscale installation
`docs/301-hardening-bootstrap.md` section 2 SHALL document an explicit APT
repository and GPG key setup for Tailscale, scoped to an explicit
`<UBUNTU_CODENAME>` placeholder, followed by `apt-get install tailscale`,
in place of the bare `curl -fsSL https://tailscale.com/install.sh | sh`
one-liner.

#### Scenario: Operator installs Tailscale over Lish
- **WHEN** an operator follows the documented step 2 install sequence over
  the Lish console on a freshly bootstrapped host
- **THEN** the GPG key and repository list are added, `apt-get update`
  succeeds, `apt-get install tailscale` succeeds, and `sudo tailscale up
  --ssh=false --advertise-tags=tag:vps` (unchanged from today) proceeds
  exactly as before

#### Scenario: Documented codename matches the host's actual release
- **WHEN** an operator fills in `<UBUNTU_CODENAME>` for a host running the
  Ubuntu LTS release this project currently targets
- **THEN** the documented value matches what `lsb_release -cs` (or
  `/etc/os-release`'s `VERSION_CODENAME`) reports on that host

### Requirement: Maintenance parity with other apt-managed packages
The documented Tailscale installation SHALL result in a host where checking
for and applying a Tailscale update uses the same `apt`-based commands as
any other host package, and the doc SHALL state this explicitly.

#### Scenario: Operator checks for a Tailscale update
- **WHEN** an operator runs `apt-cache policy tailscale` after following the
  documented install step
- **THEN** the installed and candidate versions are both visible through
  standard `apt` tooling, with no separate script or non-apt mechanism
  needed to check

### Requirement: Documented fallback for an unlisted codename
If the host's Ubuntu codename is not yet present in Tailscale's
per-codename package listing at the time an operator provisions a host,
the doc SHALL document a fallback (using the official `install.sh` script
for that host) rather than leaving the operator with no working path.

#### Scenario: Codename not yet listed
- **WHEN** an operator checks Tailscale's package listing and finds their
  host's Ubuntu codename is not yet present
- **THEN** they follow the documented fallback (`install.sh`) to complete
  installation on that host, and are not blocked from continuing bootstrap

### Requirement: Unrelated Tailscale configuration is unaffected
The ACL policy, tag definitions, `tailscale up` invocation flags, the
directional grant, and the verification/negative-case checks documented
elsewhere in section 2 SHALL remain unchanged by this capability.

#### Scenario: Post-install configuration is unchanged
- **WHEN** an operator completes the revised installation step
- **THEN** every subsequent instruction in section 2 (tagging, ACL grants,
  `tailscale status` verification, the negative-case check reaching an
  operator device) applies exactly as documented before this change, with
  no additional or different configuration required because of how the
  binary was installed
