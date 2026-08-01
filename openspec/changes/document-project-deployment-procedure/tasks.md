## 1. Fix the namespace provisioning procedure

- [x] 1.1 Add the apply command to `docs/401-k3s-setup.md` §4.4, right
      after the `namespace-template.yaml` block:
      ```bash
      sudo k3s kubectl apply -f namespace-template.yaml
      ```
      with a one-line note on substituting `<PROJECT_NAME>` consistently
      across all six references before applying.
- [x] 1.2 Add a verification block to §4.4:
      ```bash
      sudo k3s kubectl get namespace project-<PROJECT_NAME>
      sudo k3s kubectl get sa,role,rolebinding,limitrange,resourcequota -n project-<PROJECT_NAME>
      ```
      expected: namespace `Active`; all five other objects present.
- [x] 1.3 Add the RBAC-boundary proof (both directions), matching the
      pattern already used in the sibling `document-headlamp-rbac-and-access`
      change for Headlamp's own ServiceAccount:
      ```bash
      sudo k3s kubectl auth can-i '*' '*' --as=system:serviceaccount:project-<PROJECT_NAME>:project-<PROJECT_NAME>-deployer -n project-<PROJECT_NAME>
      # expect: yes
      sudo k3s kubectl auth can-i '*' '*' --as=system:serviceaccount:project-<PROJECT_NAME>:project-<PROJECT_NAME>-deployer -n admin
      # expect: no
      ```

## 2. Add the generic deployment procedure to 701-workload-handoff.md

- [x] 2.1 Add a new section "7.6 Deploying a workload into a provisioned
      namespace" (renumbering "Initial platform assumes disposable
      workload state" if needed to keep it last), opening with an explicit
      restatement of the execution boundary: this is a human-run procedure
      for the operator/project maintainer; no repository script performs
      any step of it.
- [x] 2.2 Document the prerequisite: the project's namespace/RBAC/quota
      foundation exists (link to 401 §4.4) and, for public routes, the
      Cloudflare Origin CA Secret exists (link to 401's "Origin TLS for
      public ingress").
- [x] 2.3 Document the generic object kinds a project supplies: Deployment
      or StatefulSet, Service, Ingress/IngressRoute (referencing
      `edge/cloudflare-origin-cert` for TLS), Secrets (created out-of-band,
      never committed — link to `secrets.md`), and an optional PVC —
      explicitly as common shapes, not a requirement, and explicitly
      without example manifest content (per design.md's decision to avoid
      prescribing workload architecture).
- [x] 2.4 Document where this configuration lives: the consuming project's
      own repository, never this one.
- [x] 2.5 Document the generic apply commands, scoped to the project's own
      namespace and using access already established in
      `501-administration.md` (kubectl/k9s per 5.4, or Headlamp):
      ```bash
      kubectl apply -f <project-manifest-dir>/ -n project-<PROJECT_NAME>
      # or, for a Helm-based project:
      helm install <release-name> <chart> --namespace project-<PROJECT_NAME>
      helm upgrade <release-name> <chart> --namespace project-<PROJECT_NAME>
      ```
- [x] 2.6 Document generic post-deploy verification:
      ```bash
      kubectl rollout status deployment/<name> -n project-<PROJECT_NAME>
      kubectl get pods -n project-<PROJECT_NAME>
      ```
      and note this satisfies §7.3's existing "Verification" checklist
      item — cross-reference it directly.
- [x] 2.7 Add a closing note restating that container images, charts,
      database engines, and their versions remain the consuming project's
      own decisions per §7.1 — this section names object kinds and
      platform references only.

## 3. Cross-document consistency

- [x] 3.1 Add a forward cross-reference from `docs/401-k3s-setup.md` §4.4
      to the new §7.6, so an operator who just provisioned a namespace
      knows where the next step lives.

      Done as part of task 1's §4.4 edit (single combined edit covering
      both the apply/verify/RBAC content and this forward reference).
- [x] 3.2 Re-read `docs/101-architecture.md`'s ownership table and
      non-goals list; confirm the new §7.6 content doesn't contradict
      "deployment lives in the Python project" — it should read as
      procedure documentation, not a claim that this platform deploys
      anything.

      Confirmed consistent: §7.6 explicitly states it documents a
      human-run procedure, names no repository script or automation that
      executes it, and prescribes no project-specific manifest content —
      matches the table's "(contract only; deployment lives in the Python
      project)" note and the non-goals list. Per design.md, the table
      itself is intentionally left unedited.

## 4. Verification

- [x] 4.1 Run `scripts/validate.sh` and confirm it passes with the doc
      edits in place.
- [x] 4.2 Re-read `docs/401-k3s-setup.md` §4.4 and `docs/701-workload-handoff.md`
      §7.6 together top to bottom and confirm an operator could go from
      "no project namespace exists" to "workload deployed and verified"
      using only these two sections plus the manifests their own project
      supplies.
