## 1. Add §7.7 to docs/701-workload-handoff.md

- [x] 1.1 Insert a new section "7.7 Platform readiness smoke test" after
      the existing §7.6 and before the closing "Initial platform assumes
      disposable workload state" section. Open it with the purpose
      statement: prove the full edge-to-pod path on the platform's real
      hostname before a real project depends on it, using a disposable
      generic fixture — and restate that this is a human-run drill, not a
      repository-performed or scheduled action.
- [x] 1.2 Document the apex Origin CA SAN check:
      - Check the existing certificate's SAN list (Cloudflare dashboard:
        SSL/TLS → Origin Server → the certificate, or the API) for
        `<PORTFOLIO_DOMAIN>` in addition to any `*.<PORTFOLIO_DOMAIN>`
        entry.
      - If the bare apex is missing, follow `302-cloudflare-edge.md` §1's
        existing certificate creation steps to reissue/extend coverage —
        do not define new certificate steps here, only point back.
- [x] 1.3 Document the minimal fixture and its deployment, reusing §4.4's
      namespace template and §7.6's procedure verbatim with placeholder
      substitutions:
      - Namespace: `project-smoketest` (or an operator-chosen equivalent
        placeholder), provisioned per §4.4.
      - Workload: a stock static-content image (e.g. `nginx:alpine`) with
        no custom build, no committed manifest — described inline as
        example `kubectl` invocations, not a file this repository stores.
      - Ingress: references `edge/cloudflare-origin-cert` per §7.6,
        routed at the placeholder hostname token `<PORTFOLIO_DOMAIN>`
        (the apex) for this drill specifically, since that's the gap this
        smoke test targets.
- [x] 1.4 Document verification by reference to `302-cloudflare-edge.md`
      §3's existing commands, substituting the smoke-test hostname:
      Cloudflare-proxied resolution (`dig`), successful HTTPS through
      Cloudflare (`curl`), and failed direct-origin access — plus §7.6's
      `kubectl rollout status` / `kubectl get pods` checks.
- [x] 1.5 Document the required teardown step immediately after
      verification: delete the smoke-test namespace
      (`kubectl delete namespace project-smoketest`) and any DNS record
      added solely for this test, and state explicitly that leaving the
      fixture running is not a supported outcome of this procedure.

## 2. Cross-document consistency

- [x] 2.1 Add a forward/back cross-reference: from §7.6's closing text (or
      a nearby note) to the new §7.7, and from §7.7 to §4.4, the Origin
      TLS Secret section, and `302-cloudflare-edge.md` §§1 and 3.
- [x] 2.2 Re-read `docs/101-architecture.md`'s ownership table and
      non-goals, and the `portfolio-workload-handoff` spec's "no portfolio
      application ... is deployed by this project" scenario; confirm the
      new §7.7 reads as a disposable, human-run verification drill and
      does not contradict either — no edits to either expected.

## 3. Verification

- [x] 3.1 Run `scripts/validate.sh` and confirm it passes with the doc
      edits in place.

      `markdownlint-cli2` reports 0 issues in `docs/701-workload-handoff.md`
      (the only file this change touches — `git diff --stat` confirms).
      `scripts/validate.sh` overall still fails, but only on 5 pre-existing
      `MD004`/`MD031`/`MD032` issues in `docs/601-maintenance.md`, unrelated
      to and unmodified by this change (confirmed via `git log -1` on that
      file predating this change).
- [x] 3.2 Re-read the new §7.7 top to bottom and confirm an operator could
      go from "platform layers individually verified" to "smoke test
      deployed, verified end to end on the apex, and torn down" using only
      this section plus its cross-references — with no real domain name,
      committed manifest, or repository script anywhere in the result.
