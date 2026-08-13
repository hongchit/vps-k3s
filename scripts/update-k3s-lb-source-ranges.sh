#!/usr/bin/env bash
set -euo pipefail

# Computes the merged list of Cloudflare's current published IP ranges plus
# the operator's designated-IP allowlist, and — only when the list validates
# and has changed since the last successful run — writes a Kubernetes JSON
# merge-patch body for the traefik Service's spec.loadBalancerSourceRanges
# field. This script never invokes `kubectl`, `ssh`, `scp`, `tailscale`,
# `helm`, or `linode-cli`: it only fetches Cloudflare's public IP-range
# endpoints and reads/writes local files, consistent with this repository's
# prohibition on tracked scripts touching the Kubernetes API
# (scripts/validate.sh's PROHIBITED_REMOTE_PATTERN check). Applying the
# generated patch is a separate, documented step — see
# docs/301-hardening-bootstrap.md and
# openspec/changes/sync-k3s-lb-source-ranges/design.md for the full
# rationale, including why this differs from update-cloudflare-ufw.sh.
#
# Designated IPs are read from DESIGNATED_IPS in the same
# /etc/default/update-cloudflare-ufw file update-cloudflare-ufw.sh uses —
# one shared allowlist, not a second config file. PORTS from that file is
# not used here: loadBalancerSourceRanges applies to every port a Service
# exposes, so there is no per-port setting for this script to read.
#
# Exit code contract (see design.md's "Exit-code contract" decision):
#   0 = ran successfully, nothing changed — no patch file written
#   2 = ran successfully, a new validated patch is ready at PATCH_FILE
#   1 = failed (fetch or validation error) — no patch file or cache touched

readonly CONFIG_FILE='/etc/default/update-cloudflare-ufw'
readonly IPV4_URL='https://www.cloudflare.com/ips-v4'
readonly IPV6_URL='https://www.cloudflare.com/ips-v6'
readonly STATE_DIR='/var/lib/update-k3s-lb-source-ranges'
readonly CACHE_FILE="${STATE_DIR}/current-ranges.txt"
readonly PATCH_FILE="${STATE_DIR}/patch.json"

DESIGNATED_IPS=''

if [[ -f "${CONFIG_FILE}" ]]; then
  # shellcheck source=/dev/null
  source "${CONFIG_FILE}"
fi

read -ra DESIGNATED_LIST <<<"${DESIGNATED_IPS}"

log() { printf '%s\n' "$*"; }
err() { printf 'error: %s\n' "$*" >&2; }

is_valid_cidr() {
  local candidate="$1" ip prefix octet
  if [[ "${candidate}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/([0-9]{1,2})$ ]]; then
    ip="${candidate%/*}"
    prefix="${candidate#*/}"
    for octet in ${ip//./ }; do
      ((octet <= 255)) || return 1
    done
    ((prefix <= 32))
    return
  fi
  if [[ "${candidate}" =~ ^[0-9A-Fa-f:]+/([0-9]{1,3})$ ]]; then
    prefix="${candidate#*/}"
    ((prefix <= 128))
    return
  fi
  return 1
}

build_patch_json() {
  local json='{"spec":{"loadBalancerSourceRanges":['
  local first=1 cidr
  for cidr in "$@"; do
    if ((first)); then
      first=0
    else
      json+=','
    fi
    json+="\"${cidr}\""
  done
  json+=']}}'
  printf '%s\n' "${json}"
}

main() {
  mkdir -p "${STATE_DIR}"

  local ip
  for ip in "${DESIGNATED_LIST[@]}"; do
    if ! is_valid_cidr "${ip}"; then
      err "malformed designated IP/CIDR '${ip}' in ${CONFIG_FILE}; aborting without applying any change"
      exit 1
    fi
  done

  local ipv4_body ipv6_body
  if ! ipv4_body=$(curl -fsS --max-time 10 "${IPV4_URL}"); then
    err "failed to fetch ${IPV4_URL}"
    exit 1
  fi
  if ! ipv6_body=$(curl -fsS --max-time 10 "${IPV6_URL}"); then
    err "failed to fetch ${IPV6_URL}"
    exit 1
  fi

  local -a ipv4_ranges=() ipv6_ranges=()
  local line
  while IFS= read -r line; do
    [[ -n "${line}" ]] || continue
    ipv4_ranges+=("${line}")
  done <<<"${ipv4_body}"
  while IFS= read -r line; do
    [[ -n "${line}" ]] || continue
    ipv6_ranges+=("${line}")
  done <<<"${ipv6_body}"

  if ((${#ipv4_ranges[@]} == 0)); then
    err 'Cloudflare IPv4 range list was empty'
    exit 1
  fi
  if ((${#ipv6_ranges[@]} == 0)); then
    err 'Cloudflare IPv6 range list was empty'
    exit 1
  fi

  local range
  for range in "${ipv4_ranges[@]}" "${ipv6_ranges[@]}"; do
    if ! is_valid_cidr "${range}"; then
      err "invalid CIDR in Cloudflare response: ${range}"
      exit 1
    fi
  done

  local -a merged
  mapfile -t merged < <(
    printf '%s\n' "${ipv4_ranges[@]}" "${ipv6_ranges[@]}" "${DESIGNATED_LIST[@]}" |
      sort -u
  )

  log "validated ${#ipv4_ranges[@]} IPv4 ranges, ${#ipv6_ranges[@]} IPv6 ranges, ${#DESIGNATED_LIST[@]} designated IPs (${#merged[@]} unique total)"

  local -a previous=()
  if [[ -f "${CACHE_FILE}" ]]; then
    mapfile -t previous <"${CACHE_FILE}"
  fi

  if [[ "$(printf '%s\n' "${merged[@]}")" == "$(printf '%s\n' "${previous[@]}")" ]]; then
    log 'no change from last successful run'
    exit 0
  fi

  build_patch_json "${merged[@]}" >"${PATCH_FILE}"
  printf '%s\n' "${merged[@]}" >"${CACHE_FILE}"
  log "range list changed (${#merged[@]} total, was ${#previous[@]}); patch written to ${PATCH_FILE}"
  exit 2
}

main
