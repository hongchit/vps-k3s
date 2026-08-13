#!/usr/bin/env bash
set -euo pipefail

# Manages ufw allow rules restricting inbound access on configured ports to
# Cloudflare's current published IP ranges plus a static, operator-configured
# designated-IP allowlist. Rule-management approach (tagged, idempotent
# add/purge) adapted from https://github.com/drvy/ufw-cloudflare (MIT
# licensed); this version adds response validation, fail-safe behavior on
# fetch failure, a configurable port set, and a separately-sourced
# designated-IP allowlist. See
# openspec/changes/sync-cloudflare-ips-ufw/design.md for the full rationale.
#
# Configuration is read from /etc/default/update-cloudflare-ufw (PORTS=,
# DESIGNATED_IPS=), following the conventional Ubuntu /etc/default/<name>
# pattern. See scripts/update-cloudflare-ufw.default.example for a template.

readonly CONFIG_FILE='/etc/default/update-cloudflare-ufw'
readonly IPV4_URL='https://www.cloudflare.com/ips-v4'
readonly IPV6_URL='https://www.cloudflare.com/ips-v6'
readonly CF_TAG='cloudflare-ufw-sync:cf'
readonly DESIGNATED_TAG='cloudflare-ufw-sync:designated'
readonly PURGE_PREFIX='cloudflare-ufw-sync'

PORTS='443'
DESIGNATED_IPS=''

if [[ -f "${CONFIG_FILE}" ]]; then
  # shellcheck source=/dev/null
  source "${CONFIG_FILE}"
fi

read -ra PORT_LIST <<<"${PORTS}"
read -ra DESIGNATED_LIST <<<"${DESIGNATED_IPS}"

log() { printf '%s\n' "$*"; }
err() { printf 'error: %s\n' "$*" >&2; }

usage() {
  cat <<'USAGE'
Usage: update-cloudflare-ufw.sh [--purge|-h|--help]

Fetches Cloudflare's current published IP ranges and applies them, along
with any operator-configured designated IPs, as tagged ufw allow rules on
the ports configured in /etc/default/update-cloudflare-ufw (PORTS=,
DESIGNATED_IPS=).

  --purge     Remove all rules previously added by this script and exit.
              Does not re-add anything.
  -h, --help  Show this message.
USAGE
}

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

delete_tagged_rules() {
  local match="$1"
  local -a numbers
  mapfile -t numbers < <(
    ufw status numbered 2>/dev/null |
      grep -F "# ${match}" |
      sed -nE 's/^\[ *([0-9]+)\].*/\1/p' |
      sort -rn
  )
  local number
  for number in "${numbers[@]}"; do
    ufw --force delete "${number}" >/dev/null
  done
}

add_rules() {
  local tag="$1"
  shift
  local address port
  for address in "$@"; do
    for port in "${PORT_LIST[@]}"; do
      ufw allow from "${address}" to any port "${port}" proto tcp comment "${tag}" >/dev/null
    done
  done
}

refresh_designated_ips() {
  delete_tagged_rules "${DESIGNATED_TAG}"
  if ((${#DESIGNATED_LIST[@]} > 0)); then
    add_rules "${DESIGNATED_TAG}" "${DESIGNATED_LIST[@]}"
  fi
  log "designated-IP rules applied: ${#DESIGNATED_LIST[@]} entries"
}

refresh_cloudflare_ranges() {
  local ipv4_body ipv6_body combined range
  if ! ipv4_body=$(curl -fsS --max-time 10 "${IPV4_URL}"); then
    err "failed to fetch ${IPV4_URL}"
    return 1
  fi
  if ! ipv6_body=$(curl -fsS --max-time 10 "${IPV6_URL}"); then
    err "failed to fetch ${IPV6_URL}"
    return 1
  fi

  combined="$(printf '%s\n%s\n' "${ipv4_body}" "${ipv6_body}" | sed '/^[[:space:]]*$/d')"
  if [[ -z "${combined}" ]]; then
    err 'Cloudflare IP range response was empty'
    return 1
  fi

  local -a ranges=()
  while IFS= read -r range; do
    if ! is_valid_cidr "${range}"; then
      err "invalid CIDR in Cloudflare response: ${range}"
      return 1
    fi
    ranges+=("${range}")
  done <<<"${combined}"

  delete_tagged_rules "${CF_TAG}"
  add_rules "${CF_TAG}" "${ranges[@]}"
  log "Cloudflare-sourced rules applied: ${#ranges[@]} ranges"
}

main() {
  case "${1:-}" in
    --purge)
      delete_tagged_rules "${PURGE_PREFIX}"
      log "purged all ${PURGE_PREFIX}-tagged rules"
      exit 0
      ;;
    -h | --help)
      usage
      exit 0
      ;;
  esac

  log "configured ports: ${PORTS}"
  log "configured designated IPs: ${DESIGNATED_IPS:-<none>}"

  local ip
  for ip in "${DESIGNATED_LIST[@]}"; do
    if ! is_valid_cidr "${ip}"; then
      err "malformed designated IP/CIDR '${ip}'; aborting without applying any change"
      exit 1
    fi
  done

  # Designated-IP rules depend only on local configuration, so they are
  # recomputed on every run regardless of whether the Cloudflare fetch
  # below succeeds.
  refresh_designated_ips

  if ! refresh_cloudflare_ranges; then
    err 'keeping last-known-good Cloudflare-sourced rules'
    exit 1
  fi

  log 'update-cloudflare-ufw: refresh complete'
}

main "$@"
