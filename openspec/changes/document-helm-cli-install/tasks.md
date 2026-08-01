## 1. Helm CLI installation step

- [x] 1.1 Add a new subsection to `docs/501-administration.md` (e.g. "5.2
      Helm CLI installation", renumbering the current 5.2 onward) with the
      official APT repository install sequence: install
      `curl gpg apt-transport-https`; download the repo's GPG key; **verify
      its fingerprint against the documented expected value before
      trusting it**; dearmor it into `/usr/share/keyrings/helm.gpg`; add
      the `signed-by`-scoped `/etc/apt/sources.list.d/helm-stable-debian.list`
      entry; `apt-get update`; then `apt-get install
      helm=<HELM_CLI_VERSION>` pinned to the exact string reported by
      `apt-cache madison helm`. Link to the official Helm install
      documentation.

      Implemented as an unnumbered "Installing the Helm CLI" section
      (matching this doc's existing pattern for interstitial content like
      "Publishing Headlamp over Tailscale") rather than literally
      renumbering 5.2 onward — renumbering would have broken existing
      cross-file anchors (`601-maintenance.md#52-headlamp-deployment`,
      `401-k3s-setup.md#54-kubectl-and-k9s`) for no benefit.
- [x] 1.2 Add the verification command (`helm version --short` or
      equivalent) and state the expected output matches
      `<HELM_CLI_VERSION>`.
- [x] 1.3 Note the re-run/upgrade path: `apt-cache madison helm` to see
      available versions, then `apt-get install helm=<new version>` to
      pin-upgrade; state explicitly that this repo is outside
      `unattended-upgrades`' `-security`-only scope, so Helm never
      auto-updates — version bumps stay a deliberate, reviewed step.

## 2. Fix the existing Headlamp deployment commands

- [x] 2.1 Update the `helm repo add`/`helm repo update`/`helm install`
      block in the renumbered "Headlamp deployment" subsection to the
      confirmed-working form:

      ```bash
      sudo -H helm repo add headlamp https://kubernetes-sigs.github.io/headlamp/
      sudo -H helm repo update

      sudo -H helm --kubeconfig /etc/rancher/k3s/k3s.yaml install headlamp headlamp/headlamp \
        --namespace admin \
        --version "<HEADLAMP_CHART_VERSION>" \
        --set image.tag="<HEADLAMP_APP_VERSION>" \
        --set service.type=ClusterIP \
        --set serviceAccount.create=true \
        --set serviceAccount.name=headlamp
      ```

      Keep the existing `--version`/`image.tag` pinning flags already in
      the doc's `helm install` line (the operator-confirmed command omitted
      them only because Headlamp's chart/app version wasn't the focus of
      that test). Add a one-line explanation: `sudo -H` resets `$HOME` to
      root's so Helm's local repo cache is writable; `--kubeconfig` is
      required only on `install` since `repo add`/`repo update` never talk
      to the cluster.
- [x] 2.2 Re-check every other `helm`-related reference in
      `docs/501-administration.md` (e.g. the `helm upgrade`/`rollout
      restart` recovery note in 5.5) for the same missing `sudo -H`/
      `--kubeconfig` gap, and fix any found using the same confirmed form.

## 3. Cross-document consistency

- [x] 3.1 Add a citation for the official Helm installation documentation
      to `docs/801-references.md`, matching the existing citation style for
      the Headlamp Helm chart.
- [x] 3.2 Check `docs/601-maintenance.md` and `docs/701-workload-handoff.md`
      for any other place that assumes `helm` is already installed on the
      host, and add a cross-reference to the new installation step if
      found.

      No fix needed: `601-maintenance.md`'s only other `helm` mention
      (§6.5) is illustrative prose about the upgrade workflow, not a
      runnable command assuming a pre-installed CLI; `701-workload-handoff.md`
      mentions "Helm chart"/"Helm `values.yaml`" only as checklist
      terminology, with no command to fix.

## 4. Verification

- [x] 4.1 Run `scripts/validate.sh` and confirm it passes with the doc
      edits in place (markdownlint, shell-block syntax checks, and section
      numbering/link consistency).
- [x] 4.2 Re-read `docs/501-administration.md` section 5 top to bottom and
      confirm every command is runnable in order on a freshly hardened host
      with no unstated prerequisite remaining.
