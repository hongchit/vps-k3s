## 1. Fix the helm install command and RBAC application

- [x] 1.1 Update `docs/501-administration.md` 5.2's `helm install` command
      to the final combined form (includes both this change's and the
      sibling `document-helm-cli-install` change's fixes — apply this
      exact block regardless of which change lands first):

      ```bash
      sudo -H helm repo add headlamp https://kubernetes-sigs.github.io/headlamp/
      sudo -H helm repo update

      sudo -H helm --kubeconfig /etc/rancher/k3s/k3s.yaml install headlamp headlamp/headlamp \
        --namespace admin \
        --version "<HEADLAMP_CHART_VERSION>" \
        --set image.tag="<HEADLAMP_APP_VERSION>" \
        --set service.type=ClusterIP \
        --set serviceAccount.create=true \
        --set serviceAccount.name=headlamp \
        --set clusterRoleBinding.create=false
      ```

      Add a one-line explanation of `clusterRoleBinding.create=false`:
      disables the chart's default `cluster-admin` binding so the scoped
      RBAC applied next is the only binding, not an addition to it.
- [x] 1.2 Correct the prose immediately before the `headlamp-scoped` YAML
      block: remove the "edit access within `project-*`/`admin`/`edge`
      namespaces" claim; state the manifest grants cluster-wide read-only
      access (`get`/`list`/`watch`) only, and that broader edit access is a
      separate, later step (already correctly described in the following
      paragraph).
- [x] 1.3 Add the apply command around the existing `headlamp-scoped`
      `ClusterRole`/`ClusterRoleBinding` YAML:

      ```bash
      sudo k3s kubectl apply -f - <<'EOF'
      <existing ClusterRole/ClusterRoleBinding YAML>
      EOF
      ```

## 2. Access-path clarity and token login

- [x] 2.1 Add a short note after "Publishing Headlamp over Tailscale"
      distinguishing the two tailnet access paths: kubectl/k9s (5.4) reach
      the Kubernetes API server directly on `6443`; a browser reaches
      Headlamp's UI on `443` via `tailscale serve`; Headlamp's own pod
      talks to the API server in-cluster, never via the tailnet `6443`
      path.
- [x] 2.2 Add the token-login step right after that note (and before 5.3):

      ```bash
      sudo k3s kubectl create token headlamp --namespace admin
      ```

      Document pasting the printed token into Headlamp's login screen at
      the published tailnet URL, and note the default ~1-hour token
      lifetime with regeneration (re-running the command) as the intended
      renewal path — not a static long-lived credential.

## 3. Expand 5.3 Verification into a combined K3s+administration, CLI+UI checkup

- [x] 3.1 Add a short lead-in to 5.3 framing it as the combined checkup for
      both 401 (K3s) and 501 (administration), and cross-reference
      [401-k3s-setup.md §4.3](../../../docs/401-k3s-setup.md#43-verification)
      instead of duplicating its commands — the operator re-runs those
      checks here only if they skipped straight to 5.3, otherwise this
      section just names them as already covered.
- [x] 3.2 Add: confirm the default binding is absent —
      `sudo k3s kubectl get clusterrolebinding | grep headlamp` — expected:
      exactly one line, referencing `headlamp-scoped-binding`, no binding
      to `cluster-admin`.
- [x] 3.3 Add: `auth can-i` read/write proof —
      `sudo k3s kubectl auth can-i list pods --as=system:serviceaccount:admin:headlamp -A`
      (expect `yes`) and
      `sudo k3s kubectl auth can-i delete deployments --as=system:serviceaccount:admin:headlamp -A`
      (expect `no`).
- [x] 3.4 Add: confirm the access path is live —
      `sudo systemctl status headlamp-port-forward.service` (expect
      `active (running)`) and `sudo tailscale serve status` (expect the
      `443 -> 127.0.0.1:8080` mapping listed).
- [x] 3.5 Add: browser login check — visit
      `https://<VPS_TAILSCALE_MAGICDNS_NAME>/` from an authorized tailnet
      client, expect Headlamp's token-login prompt, paste the token from
      task 2.2, expect a successful login showing the cluster overview
      scoped to the `headlamp-scoped` `ClusterRole`'s permissions (e.g.
      attempting to delete a resource from the UI is rejected).
- [x] 3.6 Add the three Headlamp-UI parity checks, each paired with the
      4.3 CLI command it cross-validates: Nodes view vs. `sudo k3s kubectl
      get nodes -o wide` (same single Ready node); Workloads/Pods view vs.
      `sudo k3s kubectl get pods --all-namespaces` (CoreDNS,
      local-path-provisioner, metrics-server, Traefik all
      Running/Ready in both places); Namespaces view vs. `sudo k3s kubectl
      get namespaces` (`kube-system`/`admin`/`edge` listed in both places).

      Implemented as a table for compactness rather than three separate
      bullet checks.
- [x] 3.7 Keep the existing positive/negative `curl`/`nc` checks in 5.3
      unchanged, reordered if needed so the full checkup reads as one
      coherent sequence (K3s-layer cross-reference → RBAC →
      access-path liveness → login → UI parity → public unreachability).

## 4. Migration note for already-deployed hosts

- [x] 4.1 Add a short callout (near 5.2 or in a "if you already deployed
      Headlamp before this fix" aside) documenting the cleanup for an
      already-deployed host: confirm the stale default binding's name via
      `sudo k3s kubectl get clusterrolebinding | grep headlamp`, then
      `sudo k3s kubectl delete clusterrolebinding <name>`, then re-run the
      section 3 checkup to confirm only `headlamp-scoped-binding` remains.

## 5. Cross-document consistency and verification

- [x] 5.0 Add a one-line forward cross-reference at the end of
      `docs/401-k3s-setup.md` §4.3 noting these checks are the first half
      of the combined checkup completed in
      [501-administration.md §5.3](../../../docs/501-administration.md#53-verification).
- [x] 5.1 Re-read `docs/301-hardening-bootstrap.md`'s ACL grant section
      (`22`, `6443`, `443`) and confirm the new access-path note in
      `501-administration.md` doesn't contradict its existing description
      of what each port is for.

      Confirmed consistent: 301's grant table already describes port 443
      as "the tailnet-facing port Headlamp is published on via `tailscale
      serve --https=443`... not any internal container port" — matches the
      new note exactly. No changes needed there.
- [x] 5.2 Run `scripts/validate.sh` and confirm it passes with the doc
      edits in place.

      Found and fixed one issue along the way: a placeholder
      `<name-from-above-that-is-not-headlamp-scoped-binding>` used hyphens,
      which `validate.sh`'s placeholder sanitizer (`<[A-Za-z0-9_]+>`)
      doesn't match, causing a false-positive malformed-shell error.
      Renamed to `<STALE_BINDING_NAME>`, consistent with this repo's
      all-caps-underscore placeholder convention.
- [x] 5.3 Re-read `docs/501-administration.md` section 5 top to bottom and
      confirm the full sequence (install → RBAC → publish → token login →
      checkup) is runnable in order with no unstated prerequisite
      remaining.
