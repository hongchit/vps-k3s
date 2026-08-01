## Context

`docs/501-administration.md` section 5.2 runs `helm repo add`, `helm repo
update`, and `helm install headlamp ...` directly on the VPS host, right
after `sudo k3s kubectl create namespace admin`. K3s installs `kubectl`
functionality via its own bundled binary (invoked as `k3s kubectl`), but
does not install Helm — Helm is always a separate client tool. Nothing in
this repo currently installs it, so an operator following the docs in
order gets `helm: command not found` on 5.2's first `helm` line. Separately,
the `helm` commands as written have no `sudo` prefix and no `KUBECONFIG`
guidance, while the `k3s kubectl` commands immediately above them do use
`sudo` — `k3s kubectl` implicitly reads `/etc/rancher/k3s/k3s.yaml` (root
`0600`) via its own bundled logic, but a separately-installed `helm` binary
has no such default and needs help reaching the cluster.

**Confirmed on a real host**: an operator ran the as-written 5.2 commands
on a live Linode host and hit exactly this. Plain `sudo helm ...` is not
enough — it still fails. The commands that actually worked:

```bash
sudo -H helm repo add headlamp https://kubernetes-sigs.github.io/headlamp/
sudo -H helm repo update
sudo -H helm --kubeconfig /etc/rancher/k3s/k3s.yaml install headlamp headlamp/headlamp \
  --namespace admin \
  --set service.type=ClusterIP \
  --set serviceAccount.create=true \
  --set serviceAccount.name=headlamp
```

Root cause: bare `sudo` preserves the invoking (operator) user's `$HOME` by
default; only `sudo -H` resets it to the target user's home (`/root`).
Helm stores its local repo cache/config under
`$HOME/.config`, `.cache`, and `.local/share/helm` — with `$HOME` still
pointing at the operator's home directory (created `700`, operator-owned,
in [301-hardening-bootstrap.md](../../../docs/301-hardening-bootstrap.md#1-lish-bootstrap-sequence)'s
operator-account setup) while the process runs as root, Helm can't read or
write its own state there. `sudo -H` fixes that for all three commands.
Separately, only `helm install` needs `--kubeconfig
/etc/rancher/k3s/k3s.yaml` — `repo add` and `repo update` never talk to the
cluster, only to Helm's local repo cache, so they need `sudo -H` alone.

## Goals / Non-Goals

**Goals:**

- Add an explicit, verifiable Helm CLI install step before 5.2, using a
  method consistent with this project's existing installer pattern (the
  official script, run interactively, per Tailscale's install step in
  [301-hardening-bootstrap.md](../../../docs/301-hardening-bootstrap.md#2-tailscale-installation-and-access-policy))
  and its existing pinned-version pattern (K3s, Headlamp chart/app,
  `system-upgrade-controller`).
- Fix the `helm` commands in 5.2 so they actually reach the cluster as
  written, using the exact `sudo -H` / `--kubeconfig` form confirmed
  working on a real host, not an untested alternative.
- Keep the fix scoped to the one doc file that needs it; no script or
  automation is introduced (this project runs installs as explicit human
  steps, per its stated environment constraints).

**Non-Goals:**

- Changing what Headlamp deploys, its chart version pinning process, or its
  RBAC scoping — untouched by this change.
- Building unattended automation (a systemd unit or repo-tracked refresh
  script) to keep Helm's version current — installing via `apt` puts it on
  the same footing as any other host package, but *automatically* applying
  its updates is a separate, deliberate operator action (see Risks below),
  unlike the Cloudflare-IP `ufw` sync work, which is a recurring,
  unattended concern by design.
- Covering Helm installation on the operator's own device — 5.4 already
  scopes `kubectl`/`k9s` installation to the operator's device, and this
  project's `helm` usage happens only on the VPS host in 5.2.

## Decisions

**Use Helm's official APT package repository (hosted at
`packages.buildkite.com/helm-linux/helm-debian`), rather than the
`get-helm-4` script or `snap`.**
Alternatives considered: the `get-helm-4` installer script (works, but each
version bump means re-running a script and manually re-verifying its
output, separate from how every other package on the host is patched) and
`snap` (Ubuntu Server 26.04 images do not guarantee `snapd` preinstalled,
and this project doesn't otherwise depend on snap packages). `apt` wins on
the maintenance concern that motivated this revision: once the repository
and key are added, checking for and applying a new Helm release is the
same `apt-cache policy helm` / `apt upgrade helm` workflow the operator
already uses for every other host package, rather than a separate
script-based procedure to remember. Per Helm's own install docs, the setup
adds a dedicated keyring file (`/usr/share/keyrings/helm.gpg`) and a
`signed-by`-scoped `sources.list.d` entry — not a bare `apt-key add` — and
the docs' own script includes a GPG key **fingerprint check** before
trusting the downloaded key, which this project's documented steps
preserve rather than skip.

**Record the Helm CLI version as an explicit placeholder
(`<HELM_CLI_VERSION>`), separate from the Headlamp chart/app version
placeholders already in 5.2, and pin it via `apt-get install
helm=<HELM_CLI_VERSION>` using the exact version string `apt-cache madison
helm` reports.**
These are two independent version axes — the Helm client version and the
chart/app version it installs — and conflating them would make the
existing chart-version-bump workflow ambiguous about which value to
change. Pinning through `apt-get install helm=<version>` (rather than
letting `apt upgrade` silently take whatever is newest) keeps this
project's "explicit, recorded version" convention intact even though the
install mechanism changed.

**Fix `sudo`/`KUBECONFIG` in the same step, not a separate change.**
The missing-binary failure and the missing-`sudo`/`KUBECONFIG` failure are
both blockers on the exact same command sequence, discovered by the same
operator run; splitting them into separate changes would leave 5.2 broken
after only the first change lands.

**Use `sudo -H` and an explicit `--kubeconfig` flag, not `KUBECONFIG=...`
exported in the shell or `sudo -E`.**
Alternatives considered: exporting `KUBECONFIG=/etc/rancher/k3s/k3s.yaml`
before the `helm` commands (works only if the operator's shell keeps that
export across all three separately-copy-pasted commands, which is easy to
lose track of and impossible to verify from the doc's static command
blocks) and `sudo -E` (preserves the operator's environment, including
`$HOME`, into the root process — the opposite of what's needed here, since
`$HOME` pointing at the operator's home directory is the actual problem).
`sudo -H` unconditionally fixes `$HOME` for every command in the block
regardless of shell state, and `--kubeconfig` as an explicit per-command
flag is self-contained and copy-paste-safe — no environment state to lose
between commands. This is also the exact form an operator confirmed
working against a real cluster, so it replaces the earlier untested
`KUBECONFIG` env var suggestion rather than sitting alongside it as an
"or" alternative.

## Risks / Trade-offs

- **[Risk] The pinned Helm CLI version silently drifts out of date** →
  Mitigation: same posture as every other pinned version in this repo (K3s,
  Headlamp chart, `system-upgrade-controller`) — reviewed and updated
  manually when touched, not automatically tracked; no new risk class
  introduced.
- **[Risk] Helm's APT repository is a third-party source outside
  `unattended-upgrades`' scope** — `50unattended-upgrades` only allows the
  `${distro_id}:${distro_codename}-security` origin
  ([601-maintenance.md](../../../docs/601-maintenance.md#61-ubuntu-unattended-security-updates)),
  so adding Helm's repo does **not** make Helm auto-update, unlike Ubuntu's
  own security packages → Mitigation: this is the intended behavior, not a
  gap — version bumps stay an explicit, reviewed `apt-get install
  helm=<new version>` step, consistent with every other pinned-version
  workflow in this project (K3s, Headlamp chart). Document this
  explicitly so an operator doesn't assume Helm patches itself.
- **[Risk] A compromised or misconfigured third-party APT repository could
  serve malicious packages** → Mitigation: the documented setup pins the
  GPG key by fingerprint before trusting it (per Helm's own install docs)
  and scopes the keyring to that one `sources.list.d` entry via
  `signed-by=`, rather than trusting the key repo-wide via a legacy
  `apt-key add`.
- **[Trade-off] One more manual step in an already long bootstrap
  sequence** → Accepted: this project's whole model is explicit,
  human-run, reviewable steps; a missing step is a correctness bug, not
  a reason to automate installation this change doesn't otherwise call for.

## Migration Plan

Documentation-only change with no host-state migration: an operator who
already has Headlamp deployed does not need to do anything retroactively.
An operator mid-bootstrap (has run 5.1 but not yet a working 5.2) simply
follows the corrected doc from the new Helm-install step onward.

**Rollback**: none needed — reverting the doc change has no effect on any
already-running host state; `helm` remains installed and usable even if
the doc changes again later.
