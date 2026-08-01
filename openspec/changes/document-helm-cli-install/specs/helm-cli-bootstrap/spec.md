## ADDED Requirements

### Requirement: Documented Helm CLI installation precedes any Helm command
`docs/501-administration.md` SHALL document an explicit Helm CLI
installation step that appears, in reading order, before the first `helm`
command in section 5.2. The step SHALL use Helm's official APT package
repository (GPG-key-fingerprint-verified) and record an explicit
`<HELM_CLI_VERSION>` placeholder, consistent with this project's existing
pinned-version documentation style.

#### Scenario: Operator follows the docs in order
- **WHEN** an operator works through `docs/501-administration.md` from
  section 5.1 onward on a freshly hardened host that has never had Helm
  installed
- **THEN** they install the Helm CLI before reaching any `helm` command,
  and the subsequent `helm repo add`/`helm repo update`/`helm install`
  commands in 5.2 succeed instead of failing with "command not found"

#### Scenario: GPG key is fingerprint-verified before being trusted
- **WHEN** an operator follows the documented APT repository setup step
- **THEN** they compare the downloaded GPG key's fingerprint against the
  documented expected value before it is dearmored into the trusted
  keyring, and the documented steps abort rather than proceed if the
  fingerprints do not match

### Requirement: Installation is verifiable and version-pinned
The documented installation step SHALL include a verification command that
confirms the installed Helm CLI matches the recorded
`<HELM_CLI_VERSION>` placeholder.

#### Scenario: Operator verifies the installed version
- **WHEN** an operator runs the documented verification command after
  installing Helm
- **THEN** the output shows a version matching the recorded
  `<HELM_CLI_VERSION>` placeholder

### Requirement: Helm commands in 5.2 correctly reach the cluster
The `helm repo add`, `helm repo update`, and `helm install` commands in
`docs/501-administration.md` section 5.2 SHALL be documented with `sudo -H`
(not bare `sudo`) on all three commands, and an explicit `--kubeconfig
/etc/rancher/k3s/k3s.yaml` flag on `helm install`, matching the exact
command sequence confirmed working against a real host.

#### Scenario: Helm install reaches the cluster without extra operator guesswork
- **WHEN** an operator runs the documented `sudo -H helm repo add`/`sudo -H
  helm repo update`/`sudo -H helm --kubeconfig
  /etc/rancher/k3s/k3s.yaml install` sequence in 5.2 exactly as written,
  immediately after `sudo k3s kubectl create namespace admin`
- **THEN** all three commands succeed: `repo add`/`repo update` can read
  and write Helm's local repo cache under root's home directory, and
  `install` successfully connects to the cluster — no permission error
  from a `$HOME` mismatch and no "kubernetes cluster unreachable" error
  from a missing kubeconfig reference

#### Scenario: Bare sudo is insufficient
- **WHEN** an operator runs the 5.2 commands with bare `sudo` instead of
  `sudo -H` (the failure mode this requirement exists to prevent)
- **THEN** `helm repo add`/`helm repo update`/`helm install` fail to
  read/write their local repo cache, because the process runs as root
  while `$HOME` still points at the operator's `700`, operator-owned home
  directory

### Requirement: Installation step is safe to re-run
The documented installation step SHALL be safe to re-run (idempotent from
the operator's perspective) without risk to existing cluster state, since
Helm is a client-only CLI tool.

#### Scenario: Operator re-runs the install step
- **WHEN** an operator re-runs the documented Helm CLI installation step
  (`apt-get install helm=<new version>`) on a host that already has Helm
  installed, for example to pick up a version bump
- **THEN** `apt` replaces the existing package version successfully, with
  no impact on any already-deployed Helm release or cluster resource, and
  no effect on the host's `unattended-upgrades` behavior for unrelated
  packages
