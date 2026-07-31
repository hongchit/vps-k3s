## Context

`docs/linode-cloudflare.md` (Phase 1) and `docs/hardening.md` (Phase 2)
currently document the following sequence:

1. Create the Linode, attach a Linode Cloud Firewall with a **temporary,
   source-IP-restricted TCP 22 rule** plus the eventual TCP 443 rule (2.2).
2. Configure Cloudflare DNS, Full (strict), and the Origin CA certificate
   (2.3) — before the host is hardened or Tailscale exists.
3. Bootstrap the host over that temporary public SSH rule (3.1).
4. A "checkpoints before restricting access" section (3.2) that already
   requires Tailscale to be verified as its final checkpoint — but Tailscale
   installation itself is documented afterward, in section 3.3, so 3.2 reads
   as a forward reference.
5. Apply the host firewall (3.4), which is also when the temporary bootstrap
   SSH rule is finally removed from the provider firewall.

This works, but has three problems the proposal calls out: it opens a public
SSH rule that Linode's Lish console makes unnecessary; it configures the
public-facing Cloudflare edge before the host behind it is hardened; and its
section numbering doesn't match its actual dependency order. Separately, the
documentation set has no IPv6 treatment, and command/verification pairing is
inconsistent (some steps show expected output inline, others defer to 3.6).

## Goals / Non-Goals

**Goals:**
- Eliminate the temporary public SSH firewall rule; use Lish for all
  pre-Tailscale hardening.
- Move Cloudflare edge configuration after host hardening and Tailscale
  verification.
- Make the document's section order match its dependency order: Tailscale
  before restriction, not restriction-checkpoints-that-reference-Tailscale
  before Tailscale.
- Add IPv6 as an explicit, verified concern in firewall, DNS, and hosts-file
  guidance.
- Number every `docs/*.md` file by run order and fix all cross-references.
- Make every state-changing command in the touched documents carry its own
  inline verification command and expected result.

**Non-Goals:**
- No change to K3s installation, administration, maintenance, or
  workload-handoff content beyond fixing their links to renamed files.
- No IPv6 support inside the K3s cluster network (pod/service CIDRs, CNI) —
  this is limited to provider firewall, DNS, and host-level reachability.
- No automation of any remote step; this remains human-operator guidance
  only, authored and validated inside the Dev Container.

## Decisions

### 1. Split into five files so the file sequence *is* the run order
`linode-cloudflare.md` and `hardening.md` split into five documents so that
reading the numbered files in order **is** the operator's run order, with no
forward references between sections in different files:

1. **Linode foundation** (`201-linode-foundation.md`): prerequisites, create
   the instance, attach a default-deny firewall with no SSH rule at all.
2. **Hardening, part 1** (`301-hardening-bootstrap.md`): Lish-only bootstrap
   (patch, hostname, timezone, operator account, key, service audit),
   Tailscale install/tag/ACL/verify, the access-path checkpoints, and the
   host firewall restriction. Ends with SSH restricted to the tailnet.
3. **Cloudflare edge** (`302-cloudflare-edge.md`): DNS, Full (strict),
   Origin CA — now safe to configure because the host behind it is already
   hardened and reachable only over Tailscale.
4. **Hardening, part 2** (`303-hardening-baseline.md`): AppArmor, persistent
   logging, unattended security updates, and the post-change/post-reboot
   verification drill — steps that don't gate Cloudflare and so run after it
   without changing any access boundary.

This replaces the earlier draft's "keep one file, just reorder sections"
approach: reordering sections within `linode-cloudflare.md` and
`hardening.md` while keeping them as two files would still leave a document
whose internal section order doesn't match the true run order once
Cloudflare is sandwiched between two hardening halves. Five smaller,
purely-sequential files are simpler to read once than two files with
non-linear internal ordering, and each stays small enough to review in one
pass. `architecture.md`'s layer table is updated to list all five under the
existing "Provider and edge" / "Host" layer rows (the layer *ownership*
doesn't change, only the file count).

### 2. Lish console replaces the temporary public SSH rule
Linode's Lish (or Glish) console is already a required prerequisite check in
2.1 and the documented break-glass recovery path throughout `hardening.md`.
Using it for the *entire* pre-Tailscale bootstrap (patch, hostname, timezone,
operator account, key install, service audit) removes the only reason a
public SSH firewall rule was ever needed. This also simplifies 2.2: the
firewall is default-deny for SSH from creation, and the only rule added
later is TCP 443, once Cloudflare is configured. The checkpoint sequence in
current 3.2 is folded into the "administrative access is proven" requirement
and re-run over Lish + Tailscale instead of Lish + temporary-SSH +
Tailscale — one fewer access path to reason about.

Trade-off: Lish sessions are slower and less convenient than SSH (no local
terminal integration, occasional console-buffer quirks). This is accepted
because it removes an entire class of exposure (public SSH, even
time-boxed) for a single-host, low-frequency bootstrap that only happens
once per Linode lifetime.

### 3. Reorder Tailscale before the checkpoints/restriction section
The current 3.2 "checkpoints" section is renumbered to follow Tailscale
installation (current 3.3), so the document reads: operator account and key
(3.1) → Tailscale install, tag, ACL, verify (new 3.2) → checkpoints
confirming all access paths (new 3.3) → host firewall restriction (new 3.4).
This is a pure reorder of existing content, not new content — the actual
operational sequence (Tailscale must work before SSH is restricted) does
not change, only the section numbering that previously obscured it.

### 4. IPv6 addressed, not assumed absent
Where the Linode has a routable IPv6 address (the default for current
Linode plans), the guidance now requires: an `AAAA` record alongside `A` in
Cloudflare, IPv6 in the Linode Cloud Firewall's TCP 443 source-range rule
(Cloudflare publishes IPv6 ranges), a `ufw` rule for TCP 443 that is
protocol-agnostic (ufw rules apply to both families by default unless an
address is specified, so this is a documentation/verification addition more
than a rule change), and the IPv6 line in `/etc/hosts` that partially exists
today made a mandatory, verified step. If a given Linode plan lacks IPv6,
the guidance requires recording that as a deliberate decision rather than
silently having no IPv6 section at all. The alternative — disabling IPv6
outright at the host (`net.ipv6.conf.all.disable_ipv6=1`) — was considered
and rejected as the default: it's extra configuration to actively turn off
something the platform already receives for free, and Cloudflare/Linode
both support it without added attack surface once the same source-range
restriction applies to both families.

### 5. File renumbering scheme: grouped hundreds, not a flat sequence
Prefixes use a hundreds-group per layer with room between groups for future
insertions, rather than a flat `01`, `02`, `03`... sequence:

| New name | Old name(s) |
| --- | --- |
| `101-architecture.md` | `architecture.md` |
| `201-linode-foundation.md` | `linode-cloudflare.md` (2.1–2.2: prerequisites, default-deny firewall) |
| `301-hardening-bootstrap.md` | `hardening.md` (3.1–3.4: Lish bootstrap, Tailscale, checkpoints, host firewall) |
| `302-cloudflare-edge.md` | `linode-cloudflare.md` (2.3–2.5: DNS, Origin CA, edge verification, range review) |
| `303-hardening-baseline.md` | `hardening.md` (3.5–3.6: AppArmor, logging, unattended updates, verification) |
| `401-k3s-setup.md` | `k3s-setup.md` |
| `501-administration.md` | `administration.md` |
| `601-maintenance.md` | `maintenance.md` |
| `701-workload-handoff.md` | `workload-handoff.md` |
| `801-references.md` | `references.md` |

The hundreds digit identifies the layer/phase group (1 = overview, 2 =
provider foundation, 3 = host — split around Cloudflare, 4 = cluster, 5 =
administration, 6 = maintenance, 7 = workload, 8 = references); the group
leaves room (e.g. `304`, `402`) for a future file to be inserted into a
phase without renumbering every later file. Within each file, sections use
plain local numbering (`## 1.`, `## 2.`...) rather than tying section
numbers to the file's hundreds prefix, and cross-file references use
Markdown links to the target file and anchor rather than a "Phase N.M"
label, since the hundreds prefix is a file-group identifier, not a section
outline.

`roadmap.md` and `secrets.md` are cross-cutting (not a single sequence step)
and stay unprefixed at the repo root of `docs/`. `README.md`'s project guide
list and `scripts/validate.sh`'s required-file list are updated to the full
ten-file list above.

## Risks / Trade-offs

- **[Risk] Renumbering breaks external bookmarks/links to old filenames** →
  Mitigation: this is a pre-production documentation repository with no
  external consumers yet (confirmed by the single-operator, disposable-demo
  scope in `architecture.md`); no redirect or compatibility shim is needed.
- **[Risk] Splitting or reordering `linode-cloudflare.md` content could
  silently drop a requirement (e.g., the firewall verification command)
  during the rewrite** → Mitigation: tasks.md includes an explicit diff-review
  step against the current file content before deletion, and
  `scripts/validate.sh` is re-run after renumbering to confirm all
  documented required files still resolve.
- **[Risk] Lish-only bootstrap is slower and operators may be tempted to
  fall back to a "just this once" temporary SSH rule** → Mitigation: the
  spec requirement explicitly states no step SHALL depend on or instruct
  adding a public SSH rule; the design calls this out as a deliberate,
  permanent removal, not a suggestion.
- **[Trade-off] IPv6 verification doubles some verification commands (IPv4
  and IPv6 variants)** → Accepted: the project's own style rule already
  requires verification with expected results per command; showing both
  families is consistent with that rule, not an exception to it.

## Migration Plan

1. Split and rewrite `linode-cloudflare.md` and `hardening.md` content per
   Decisions 1–4 into their five target files, still under working names at
   this stage if needed, to keep the diff reviewable.
2. Update the two touched capability spec deltas (already drafted in this
   change) and cross-check every requirement against the rewritten text.
3. `git mv`/create all ten `docs/*.md` files to their final numbered names
   per Decision 5 (`roadmap.md`/`secrets.md` stay unprefixed) in a single
   commit-sized step, using `git mv` where content moves 1:1 and preserving
   history for split files by moving the original first, then extracting.
4. Update `README.md`'s project guide list, `scripts/validate.sh`'s
   required-file list, and every relative Markdown link between docs to the
   new filenames.
5. Run `scripts/validate.sh` and `openspec validate --strict` and fix any
   broken link or missing-file failure before considering the change done.

Rollback: this is a documentation-only change with no remote or runtime
effect; rollback is a plain `git revert` of the renaming and content commits.

## Open Questions

Both questions below are resolved; see Decisions 1 and 5 for the settled
approach. Kept here for traceability.

- ~~Should `linode-cloudflare.md` split into two files...?~~ **Resolved**:
  split into five files total (Decision 1), using a grouped hundreds-prefix
  scheme applied to every `docs/*.md` file, not just these two (Decision 5).
- ~~Exact two-digit prefix scheme for `roadmap.md`/`secrets.md`...?~~
  **Resolved**: left unprefixed.

