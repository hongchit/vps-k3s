## Why

[Private cluster administration](../../../docs/501-administration.md#52-headlamp-deployment)
runs `helm repo add`, `helm repo update`, and `helm install` directly on the
VPS host to deploy Headlamp, but nothing before that step ever installs the
Helm CLI itself — K3s bundles `kubectl` (as `k3s kubectl`), not Helm. An
operator following the docs in order hits `helm: command not found` on a
freshly hardened host. This change adds the missing installation step so
the documented sequence actually works end to end.

## What Changes

- Add an explicit Helm CLI installation step to
  `docs/501-administration.md`, placed immediately before section 5.2
  ("Headlamp deployment"), using Helm's official APT package repository
  (GPG key added with a fingerprint check, `signed-by`-scoped
  `sources.list.d` entry, then `apt-get install helm=<HELM_CLI_VERSION>`
  pinned to the version reported by `apt-cache madison helm`) — chosen
  over the script-based installer so future Helm version bumps use the
  same `apt`-based workflow as every other package on the host, instead of
  a separate script re-run. This still follows this project's existing
  pattern of explicit, recorded version pins (K3s version, Headlamp
  chart/app version, `system-upgrade-controller` version).
- Fix the `helm repo add`/`helm repo update`/`helm install` commands in 5.2
  to use `sudo -H` (not bare `sudo`) and, for `install` only, an explicit
  `--kubeconfig /etc/rancher/k3s/k3s.yaml` flag — confirmed working against
  a real host; bare `sudo` fails because it preserves the operator's
  `$HOME`, and Helm can't read/write its local repo cache under a
  `700`, operator-owned home directory while running as root.
- Add verification (`helm version`, pinned version match) and a recovery
  note (re-running the installer script is safe/idempotent; no cluster
  state is at risk since Helm is a client-only CLI).

## Capabilities

### New Capabilities

- `helm-cli-bootstrap`: installing, pinning, verifying, and safely
  re-running the Helm CLI installation on the VPS host before any
  `helm`-based deployment step.

### Modified Capabilities

(none — no existing `openspec/specs/` capability governs this)

## Impact

- **Documentation**: `docs/501-administration.md` (new step before 5.2,
  and a `sudo`/`KUBECONFIG` correction to the existing `helm repo
  add`/`helm repo update`/`helm install` commands in 5.2).
  `docs/801-references.md` gains a citation for the official Helm install
  documentation, matching this project's existing citation practice for
  Headlamp/K3s.
- **Host system**: adds Helm's APT repository entry
  (`/etc/apt/sources.list.d/helm-stable-debian.list`), its GPG keyring
  (`/usr/share/keyrings/helm.gpg`), and the `helm` package (installed at
  `/usr/bin/helm`, `apt`'s standard location) on the VPS — a client-only
  CLI, no new daemon or credential, and one more `apt` source alongside
  Ubuntu's own on an otherwise minimal-surface host.
- **Out of scope**: this does not change what Headlamp deploys, its RBAC
  scoping, or any other Helm-based workload; it only fixes the missing
  prerequisite step for running `helm` at all.
