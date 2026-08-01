## Context

`301-hardening-bootstrap.md` section 2 step 2 currently reads:

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up --ssh=false --advertise-tags=tag:vps
```

`install.sh` detects the OS and, on Debian/Ubuntu, adds Tailscale's APT
repository and GPG key before calling `apt install tailscale` internally —
it is a convenience wrapper around the same APT mechanism this change makes
explicit, not a different install path. This step runs over the **Lish
console**, before Tailscale itself is installed — it is the very
mechanism this project depends on to ever reach the host over Tailscale SSH
at all, so any change here must not introduce a step that can silently fail
and leave the operator without a documented recovery path back to Lish.

## Goals / Non-Goals

**Goals:**

- Make the APT repository/GPG key setup explicit and reviewable in the doc,
  instead of hidden inside `install.sh`.
- Put Tailscale on the same `apt-cache policy tailscale` / `apt upgrade
  tailscale` maintenance footing as Helm (`document-helm-cli-install`) and
  Ubuntu's own packages.
- Record the Ubuntu codename Tailscale's repository is scoped to as an
  explicit placeholder, per this project's pinned/recorded-value
  convention.
- Preserve the exact same end state — a working `tailscale` binary,
  installable and upgradable via `apt` — so nothing about step 2's
  remaining `tailscale up`/ACL/verification content needs to change.

**Non-Goals:**

- Changing anything about the ACL policy, tags, `tailscale up` flags, or
  the directional grant — all defined later in section 2 and untouched by
  how the binary is installed.
- Automating Tailscale version upgrades — like Helm, this stays a manual,
  deliberate `apt upgrade tailscale` an operator runs when they choose to,
  not a systemd timer.
- Solving codename support for hypothetical future Ubuntu releases beyond
  documenting today's known value and a fallback for the case where a
  future release isn't yet listed (see Risks below).

## Decisions

**Use the explicit APT repository setup (GPG key + `sources.list.d` entry)
scoped to the host's Ubuntu codename, rather than continuing to use
`install.sh`.**
Alternative considered: keep `install.sh` since it already uses apt
internally and works reliably. Rejected as the sole method because the
project's stated goal (per the user's request that motivated this change)
is easier long-term maintenance through a visible, git-documented apt
source — an operator (or a future reader of this repo) cannot see from
`curl | sh` alone that Tailscale is even on apt, or what repository it
came from, without inspecting the live host. The explicit form costs one
extra documented step and gains a reviewable, auditable install matching
the same shape as Helm's.

**Record `<UBUNTU_CODENAME>` as an explicit placeholder, with today's
confirmed value (`resolute`, for Ubuntu 26.04 LTS) noted in the doc,
rather than a shell one-liner that auto-detects it (e.g. `$(lsb_release
-cs)`).**
Alternative considered: auto-detect the codename with `lsb_release -cs` or
`. /etc/os-release; echo $VERSION_CODENAME` inline in the command, avoiding
a placeholder entirely. Rejected as the default because this project
records other environment-specific values as explicit placeholders (e.g.
`<HOST_NAME>`, `<OPERATOR_TIMEZONE>`) precisely so the operator consciously
confirms them rather than trusting an auto-detected value silently — and
because auto-detection is exactly what breaks first if a brand-new LTS
codename isn't yet in Tailscale's repository listing (see the next
Decision). The doc can still show the `lsb_release -cs` command as how to
*obtain* the value to fill into the placeholder, without making it the
literal command that runs unattended.

**Document a same-host fallback to `install.sh` for the case where the
current Ubuntu codename is not yet listed at
`pkgs.tailscale.com/stable/ubuntu/`, rather than blocking or silently
using a different codename's repository.**
Verified at proposal time that `resolute` (Ubuntu 26.04 LTS) is already
listed, so this is a documented contingency, not today's actual state.
Alternatives considered: (a) point a new LTS at the previous LTS codename's
repository (e.g. `noble` packages on a `resolute` host) — rejected because
Tailscale scopes repos per codename specifically to match each release's
library/dependency versions, and using a mismatched one risks a broken
install that's hard to diagnose from Lish; (b) block bootstrap entirely
until Tailscale adds codename support — rejected because this project's
bootstrap sequence has no reason to stall on a packaging-catalog lag when a
known-working fallback already exists. `install.sh` remains fully
supported by Tailscale and reaches the same install outcome, so it is the
documented one-time fallback, with a note to switch to the explicit apt
method once the codename is listed.

## Risks / Trade-offs

- **[Risk] Tailscale changes its package repository URL scheme or key
  location** → Mitigation: this is the same class of risk `install.sh`
  itself carries (it fetches from the same infrastructure); the doc links
  to Tailscale's live package page so an operator hitting a 404 on the
  documented URL has an immediate path to the current instructions.
- **[Risk] This step runs before Tailscale exists on the host, over Lish
  only** → Mitigation: no change from today's `install.sh` step in this
  respect — if `apt-get install tailscale` fails, the operator is still on
  the original Lish session (per the existing checkpoint sequence in
  section 3) and can retry or fall back, exactly as they could if
  `install.sh` itself failed.
- **[Trade-off] Longer, more explicit install step vs. one `curl | sh`
  line** → Accepted: matches this project's general preference for
  reviewable, explicit steps over convenience one-liners (e.g. Helm's apt
  method, Cloudflare Origin CA handling), and the extra lines are a
  one-time cost paid once per host provisioning.

## Migration Plan

Documentation-only change with no host-state migration: a host already
bootstrapped via `install.sh` has an equivalent, already-working Tailscale
install (`install.sh` used the same apt mechanism under the hood on
Ubuntu) — nothing to redo. A host mid-bootstrap simply follows the revised
step 2 instead.

**Rollback**: none needed — reverting the doc change has no effect on any
already-installed Tailscale client.
