# Flux GitOps Platform

Reviewed: 2026-08-14

This phase installs [Flux](https://fluxcd.io/) as shared K3s infrastructure
on the cluster from [Single-node K3s setup](401-k3s-setup.md), and defines
the repeatable procedure an operator follows to onboard a portfolio
project onto it. Flux is installed **once per cluster**, never per project
— see [Architecture and responsibilities](101-architecture.md) for how this
layer relates to the host, cluster, administration, and workload layers.
Project reconciliation runs under a namespace-scoped, least-privilege
`flux-deployer` ServiceAccount, never under the Flux controllers' own
privileges. All installation and onboarding commands in this document are
run by a human operator over SSH (via Tailscale) or from the operator's own
device against the kubeconfig from [Single-node K3s setup
§4.5](401-k3s-setup.md#45-kubeconfig-and-token-handling); no repository
script performs any remote-cluster action.

**Prerequisite**: [Single-node K3s setup](401-k3s-setup.md) is installed
and verified, including the platform's Origin TLS Secret and `TLSStore`
from [§ Origin TLS for public
ingress](401-k3s-setup.md#origin-tls-for-public-ingress).

## 1. Installing the Flux CLI

The Flux CLI (`flux`) is a separate client tool this platform needs before
§2 can run — Flux publishes it as a checksummed GitHub release binary
rather than through a first-party APT repository, so it's installed the
same way K3s itself is pinned: an explicit version, downloaded once,
verified against its published checksum before use.

Record the selected version here once chosen for this deployment
(check the [Flux release list](https://github.com/fluxcd/flux2/releases)
for the current stable release at review time):
`FLUX_VERSION="<FLUX_VERSION>"` (placeholder — a generic example version is
fine for documentation purposes).

```bash
FLUX_VERSION="<FLUX_VERSION>"
FLUX_ARCH="amd64"   # or arm64, matching the operator device
TMPDIR="${TMPDIR:-/tmp}"

curl -fsSL -o "${TMPDIR}/flux.tar.gz" \
  "https://github.com/fluxcd/flux2/releases/download/v${FLUX_VERSION}/flux_${FLUX_VERSION}_linux_${FLUX_ARCH}.tar.gz"
curl -fsSL -o "${TMPDIR}/flux_checksums.txt" \
  "https://github.com/fluxcd/flux2/releases/download/v${FLUX_VERSION}/flux_${FLUX_VERSION}_checksums.txt"

# Verify the downloaded tarball against the published checksum before
# extracting — abort rather than proceed on a mismatch, since this binary
# will run with cluster-reaching credentials.
(cd "${TMPDIR}" && sha256sum --ignore-missing -c flux_checksums.txt)

tar -xzf "${TMPDIR}/flux.tar.gz" -C "${TMPDIR}" flux
sudo install -o root -g root -m 0755 "${TMPDIR}/flux" /usr/local/bin/flux
rm -f "${TMPDIR}/flux.tar.gz" "${TMPDIR}/flux_checksums.txt" "${TMPDIR}/flux"
```

Verify the installed version matches what was pinned:

```bash
flux version --client
```

**Keeping the Flux CLI current**: like Helm's APT repository
([Private cluster administration](501-administration.md#installing-the-helm-cli)),
this is a manually-tracked third-party source outside
`unattended-upgrades`. Check the release list and repeat the steps above
with a new `FLUX_VERSION` deliberately, not automatically.

## 2. Selecting and installing Flux

Choose an explicit Flux release from the same [release
list](https://github.com/fluxcd/flux2/releases) used in §1 — the CLI and
the in-cluster controllers should be installed from matching versions.

Install only the two controllers this platform's design requires —
`source-controller` (watches Git repositories) and `kustomize-controller`
(reconciles Kustomizations) — into a dedicated `flux-system` namespace.
`helm-controller` and `notification-controller` are deliberately excluded:
this platform does not reconcile Flux `HelmRelease` objects (project
manifests are plain Kubernetes YAML or Kustomize, per [Portfolio workload
handoff](701-workload-handoff.md)), and controller-level alerting is out of
scope for this phase (see the change's `design.md` Open Questions).
Installation requires no project or application credential — Flux's own
controllers need no Git token to watch a public repository (§7).

```bash
sudo flux install \
  --kubeconfig=/etc/rancher/k3s/k3s.yaml \
  --version="v${FLUX_VERSION}" \
  --namespace=flux-system \
  --components=source-controller,kustomize-controller
```

This applies Flux's CRDs and controller Deployments directly — it does not
create or require a bootstrap Git repository of its own; this platform's
Flux installation is managed by this documentation, the same way K3s itself
is ([Single-node K3s setup §4.2](401-k3s-setup.md#42-installation)), not by
Flux managing its own manifests recursively.

## 3. Verifying the Flux installation

```bash
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml check
sudo kubectl get pods -n flux-system
sudo kubectl get crd | grep toolkit.fluxcd.io
```

Confirm:

- **`flux check`** reports the Kubernetes version compatible and every
  installed controller (`source-controller`, `kustomize-controller`)
  healthy — no `helm-controller`/`notification-controller` line should
  appear, since §2 installed only the two required components.
- **Controller pods**: both report `Running`/`Ready` in `flux-system`.
- **CRDs**: at minimum `gitrepositories.source.toolkit.fluxcd.io` and
  `kustomizations.kustomize.toolkit.fluxcd.io` are present.

## 4. Flux upgrade and rollback

Flux's installation is declarative and re-running §2's `flux install` with
a new `FLUX_VERSION` is the upgrade path — it reconciles the installed
CRDs/controllers to match the newly pinned version in place:

```bash
FLUX_VERSION="<NEW_FLUX_VERSION>"
sudo flux install \
  --kubeconfig=/etc/rancher/k3s/k3s.yaml \
  --version="${FLUX_VERSION}" \
  --namespace=flux-system \
  --components=source-controller,kustomize-controller
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml check
```

**Rollback**: re-run the same command with the previous `FLUX_VERSION` —
`flux install` is idempotent and converges the cluster to whichever
version's manifests it was last run with. Re-run §3's verification after
either direction to confirm.

## 5. Flux removal and recovery

```bash
sudo flux uninstall \
  --kubeconfig=/etc/rancher/k3s/k3s.yaml \
  --namespace=flux-system
```

This removes the Flux controllers, their CRDs, and (per the Flux CLI's own
documented default at the pinned version — review this against
`flux uninstall --help` before running in a real recovery) the
`GitRepository`/`Kustomization` custom resources those CRDs define. It does
**not** remove the Kubernetes objects (Deployments, Services, Ingresses)
Flux previously reconciled into project namespaces — those remain running,
un-reconciled, until Flux is reinstalled or an operator removes them
directly.

**Recreation** follows §1 through §3 again, against either the same
cluster or a freshly rebuilt one per [Single-node K3s setup
§4.6](401-k3s-setup.md#46-service-inspection-recreation-and-limitations).
Because Flux's installation is fully specified by the pinned version and
the `--components` flag above, it is deterministically reconstructable —
consistent with this platform's existing recreation posture. Project
onboarding resources (§7–§9) are reconstructed per project from each
project's own retained onboarding config file, not from cluster state.

## 6. Project reconciliation identity

Every project `Kustomization` (§9) sets `spec.serviceAccountName` to that
project environment's own `flux-deployer` ServiceAccount. Flux's
`kustomize-controller` then reconciles that Kustomization by
**impersonating** the named ServiceAccount — every object it creates,
updates, or deletes is subject to exactly the RBAC bound to
`flux-deployer` in that namespace, never the `kustomize-controller`'s own
(broader, platform-level) permissions.

```bash
sudo kubectl auth can-i '*' '*' --as=system:serviceaccount:flux-system:kustomize-controller
# expect: no (unrestricted) — the controller's own ServiceAccount is not
# the identity project reconciliation actually runs as
```

A project `Kustomization` rendered without `spec.serviceAccountName` set
reconciles as the controller's own service account instead of the intended
`flux-deployer` — §9's rendered output always sets this field explicitly;
treat its absence in any hand-edited Kustomization as a defect to fix
before applying.

## 7. Project onboarding input

Onboarding a project (or a new environment for an existing project) starts
from a small, non-secret YAML file the operator writes by hand — it names
what the project needs, not how this cluster is reached:

```yaml
# k3s-project-onboarding.yaml
project:
  name: <PROJECT_NAME>
  repository: https://github.com/<OWNER>/<REPOSITORY>
  branch: main

environments:
  - name: poc
    namespace: project-<PROJECT_NAME>-poc
    path: deploy/<STAGE>/poc
  - name: persistent
    namespace: project-<PROJECT_NAME>
    path: deploy/<STAGE>/persistent

ingress:
  public: true
  hostnames:
    - <PROJECT_NAME>.<PORTFOLIO_DOMAIN>

resources:
  quotaProfile: small
```

`repository` SHALL be an `https://` URL to a public repository — this
platform does not configure a Git credential for `GitRepository` sources
(§9), so a private source repository is out of scope for this procedure as
written. `resources.quotaProfile` currently supports only `small`
(the same bounds as the existing tenancy-foundation example in
[Single-node K3s setup
§4.4](401-k3s-setup.md#44-bounded-multi-project-tenancy-foundations)); a
project needing more follows the resize-checkpoint escalation in
[Portfolio workload handoff
§7.5](701-workload-handoff.md#75-resize-checkpoints) instead of a wider
profile.

This file has no field for a VPS address, Tailscale address, Kubernetes
API endpoint, kubeconfig, K3s token, or any credential — every value in it
is safe to also paste into an issue, a chat message, or the project's own
repository.

## 8. Rendering project onboarding resources

`scripts/render-project-onboarding.sh` reads the file from §7 and writes,
per environment, the eight Kubernetes manifests project onboarding needs
(`namespace.yaml`, `serviceaccount.yaml`, `role.yaml`, `rolebinding.yaml`,
`limitrange.yaml`, `resourcequota.yaml`, `gitrepository.yaml`,
`flux-kustomization.yaml`), plus one `deployment-target.yaml` descriptor
(§10) derived from the same input.

**Prerequisite: `yq` and `jq`.** The script requires
[mikefarah/yq](https://github.com/mikefarah/yq) (the Go implementation)
specifically — **not** the similarly-named Python/jq-wrapper `yq` that
`apt install yq` resolves to on many Debian/Ubuntu systems. The two tools
share a name but not a CLI: running this script against the wrong `yq`
fails with a confusing `jq: Unknown option -o` error (the wrong `yq`
forwarding an unrecognized flag straight to its internal `jq` call) rather
than a clear "wrong tool" message — the script's own `check_yq()` preflight
now catches this and explains it, but installing the right binary up front
avoids it entirely:

```bash
YQ_VERSION="<YQ_VERSION>"   # check https://github.com/mikefarah/yq/releases for the current release
YQ_ARCH="amd64"             # or arm64, matching the host
sudo curl -fsSL -o /usr/local/bin/yq \
  "https://github.com/mikefarah/yq/releases/download/v${YQ_VERSION}/yq_linux_${YQ_ARCH}"
sudo chmod 0755 /usr/local/bin/yq
yq --version   # expect output containing "mikefarah"
```
Or install the latest version of yq:
```bash
sudo wget https://github.com/mikefarah/yq/releases/latest/download/yq_linux_amd64 -O /usr/local/bin/yq &&\
    sudo chmod +x /usr/local/bin/yq
yq --version
```

Verify the downloaded binary's checksum against the value published for
that exact asset on the release page before trusting it, the same
principle as the Flux CLI checksum verification in [§1](#1-installing-the-flux-cli)
— the exact checksum-file layout for this release should be reviewed at
install time rather than assumed. `jq` itself is a common package
(`sudo apt-get install jq`) and does not have this naming collision.

```bash
scripts/render-project-onboarding.sh \
  --config k3s-project-onboarding.yaml \
  --output /tmp/<PROJECT_NAME>-onboarding
```

This script only reads the local config file and writes local files — it
never invokes `kubectl`, `flux`, `helm`, `ssh`, or `tailscale`
(`scripts/validate.sh` enforces this for every tracked script). Nothing is
applied to the cluster by this step.

**Review every rendered file** before continuing to §9 — this is the
review checkpoint the whole render/apply split exists for. In particular
confirm:

- Each environment's `role.yaml` matches the least-privilege shape below
  (§9's verification repeats this as a post-apply check).
- `gitrepository.yaml`'s `spec.url` is the intended public repository and
  `spec.ref.branch` is the intended protected/reviewed branch.
- `flux-kustomization.yaml`'s `spec.path` matches where that environment's
  manifests actually live in the project's repository.

Each rendered `role.yaml` grants only:

| Resource | apiGroup | Verbs |
| --- | --- | --- |
| `deployments` | `apps` | get, list, watch, create, update, patch, delete |
| `ingresses` | `networking.k8s.io` | get, list, watch, create, update, patch, delete |
| `services` | (core) | get, list, watch, create, update, patch, delete |
| `replicasets` | `apps` | get, list, watch |
| `pods` | (core) | get, list, watch |

Nothing else — no `secrets`, no `roles`/`rolebindings`, no `nodes`, no
`namespaces`, no `clusterroles`/`clusterrolebindings` — is granted. A
project needing a resource kind outside this table (a `CronJob`, a
`PersistentVolumeClaim`) extends its own namespace's `Role` as a
deliberate, reviewed, separate step — the generator does not anticipate
every future kind.

## 9. Applying rendered onboarding resources

Apply the reviewed directory from §8 directly — this step is intentionally
a documented `kubectl` command, not part of the render script, so nothing
reaches the cluster that wasn't already reviewed:

```bash
sudo kubectl apply -f /tmp/<PROJECT_NAME>-onboarding/poc/
sudo kubectl apply -f /tmp/<PROJECT_NAME>-onboarding/persistent/
```

(repeat per rendered environment directory; `deployment-target.yaml` at the
top level of the output directory is not applied to the cluster — it is
the descriptor handed to the project, per §10).

**Verify** the platform resources exist:

```bash
sudo kubectl get namespace project-<PROJECT_NAME>-poc project-<PROJECT_NAME>
sudo kubectl get sa,role,rolebinding,limitrange,resourcequota \
  -n project-<PROJECT_NAME>-poc
sudo kubectl get gitrepositories,kustomizations -n project-<PROJECT_NAME>-poc
```

Expect both namespaces `Active`, all five RBAC/quota objects present per
namespace, and the `GitRepository`/`Kustomization` recognized (they may
take up to their configured `interval` to first reconcile — see §11's
acceptance gate for the readiness check itself).

**Verify the RBAC boundary**, both directions, matching the pattern
already used for the platform's own tenancy foundation
([Single-node K3s setup
§4.4](401-k3s-setup.md#44-bounded-multi-project-tenancy-foundations)):

```bash
sudo kubectl auth can-i patch deployments \
  --as=system:serviceaccount:project-<PROJECT_NAME>-poc:flux-deployer \
  -n project-<PROJECT_NAME>-poc
# expect: yes

sudo kubectl auth can-i get secrets \
  --as=system:serviceaccount:project-<PROJECT_NAME>-poc:flux-deployer \
  -n project-<PROJECT_NAME>-poc
# expect: no

sudo kubectl auth can-i list pods \
  --as=system:serviceaccount:project-<PROJECT_NAME>-poc:flux-deployer \
  -n admin
# expect: no
```

## 10. Deployment-target descriptor

§8 also writes `deployment-target.yaml` at the top of the rendered output
directory — a sanitized, machine-readable summary of what §9 just applied,
safe to copy into the project's own repository or hand to its maintainer:

```yaml
apiVersion: portfolio.platform/v1alpha1
kind: DeploymentTarget
metadata:
  name: <PROJECT_NAME>
spec:
  deploymentModel: flux
  repository:
    trackedBranch: main
  environments:
    poc:
      namespace: project-<PROJECT_NAME>-poc
      manifestPath: deploy/<STAGE>/poc
      fluxKustomization: <PROJECT_NAME>-poc
    persistent:
      namespace: project-<PROJECT_NAME>
      manifestPath: deploy/<STAGE>/persistent
      fluxKustomization: <PROJECT_NAME>-persistent
  ingress:
    controller: traefik
    public: true
    publicTrafficMustUseCloudflare: true
    tlsMode: platform-default-origin-certificate
  images:
    immutableDigestRequired: true
  reconciliation:
    prune: true
    healthWait: true
```

Because this file is generated from the same §7 input that produced the
platform resources in §8, its namespace and Flux object names cannot drift
from what was actually applied — there is one source of these values, not
a separately-retyped copy. It contains no Secret data, VPS/Tailscale
address, kubeconfig, token, or certificate material; see §12's acceptance
gate for the check that confirms this before handoff.

## 11. Secret ownership

Three categories, none of which put plaintext in Git:

- **Platform secrets** — owned exclusively by the platform. Example: the
  Cloudflare Origin CA private key
  ([Single-node K3s setup: Origin TLS for public
  ingress](401-k3s-setup.md#origin-tls-for-public-ingress)).
- **Project bootstrap secrets** — created by the operator directly in a
  project's namespace, out-of-band, never committed. Example: a private
  GHCR pull credential:

  ```bash
  sudo kubectl create secret docker-registry ghcr-pull \
    --namespace project-<PROJECT_NAME> \
    --docker-server=ghcr.io \
    --docker-username=<GHCR_USERNAME> \
    --docker-password=<GHCR_PACKAGE_READ_TOKEN>
  ```

  The deployment-target descriptor (§10) may name this Secret
  (`images.pullSecretName: ghcr-pull`) but never its contents.
- **Application runtime secrets** — owned by the project (database
  passwords, API credentials), provisioned out-of-band the same way, and
  only referenced — never required in plaintext in Git — by the project's
  reconciled manifests. Flux reconciles a `Deployment` that references such
  a Secret by name without ever reading or requiring the Secret's value
  itself.

## 12. Acceptance gate before handoff

Run before sharing §10's descriptor with a project maintainer, and after
any change to a project's onboarding:

```bash
sudo flux --kubeconfig=/etc/rancher/k3s/k3s.yaml check
sudo kubectl get gitrepositories,kustomizations -A
```

Expect Flux controllers `Ready` and the project's `GitRepository`/
`Kustomization` present and, once the tracked path exists and has content,
`Ready`.

Repeat §9's RBAC `auth can-i` checks (both permitted and denied
directions).

```bash
sudo kubectl get limitrange,resourcequota -n project-<PROJECT_NAME>-poc
```

Expect both present (quota/limits check).

```bash
sudo kubectl get secret cloudflare-origin-cert -n edge
sudo kubectl get tlsstore default -n edge -o yaml
```

Expect the platform Origin certificate Secret present and the `TLSStore`
resolving it — see [Single-node K3s setup: Origin TLS for public
ingress](401-k3s-setup.md#origin-tls-for-public-ingress) for what "resolve"
means at the Traefik version actually installed.

```bash
sudo kubectl get secret ghcr-pull -n project-<PROJECT_NAME> \
  -o jsonpath='{.type}{"\n"}'
```

(only for a project using a private registry pull Secret) Expect the
Secret present with type `kubernetes.io/dockerconfigjson` — this command
prints only the type, never `-o yaml`/`-o json`, since that would print the
Secret's contents.

If every check above passes, the project's `deployment-target.yaml` is
ready to hand off. If any RBAC check returns the wrong answer (`flux-deployer`
can read Secrets, or cannot patch its own namespace's Deployments), fix the
rendered `role.yaml`/`rolebinding.yaml` (§8) and re-apply (§9) before
proceeding — do not hand off a descriptor for a namespace that failed this
gate.
