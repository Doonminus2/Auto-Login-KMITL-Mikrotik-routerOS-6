#!/usr/bin/env bash
# KMITL Auto-Login for Linux Servers
# Ported from Doonminus2/Auto-Login-KMITL-Mikrotik-routerOS-6 (RouterOS v6)
# Requires: bash, curl, ip (iproute2)

set -u

CONFIG_FILE="${KMITL_CONFIG_FILE:-/etc/kmitl-autologin.env}"

# Load config file if it exists
if [[ -f "$CONFIG_FILE" ]]; then
  # shellcheck disable=SC1090
  source "$CONFIG_FILE"
fi

# Configuration defaults
KMITL_USERNAME="${KMITL_USERNAME:-}"
KMITL_PASSWORD="${KMITL_PASSWORD:-}"
KMITL_INTERFACE="${KMITL_INTERFACE:-}"
KMITL_IP="${KMITL_IP:-}"
KMITL_MAC="${KMITL_MAC:-}"
KMITL_ACIP="${KMITL_ACIP:-10.252.13.10}"
KMITL_LOGIN_URL="${KMITL_LOGIN_URL:-https://portal.kmitl.ac.th:19008/portalauth/login}"
KMITL_HEARTBEAT_URL="${KMITL_HEARTBEAT_URL:-https://nani.csc.kmitl.ac.th/network-api/data/}"
KMITL_CHECK_URL="${KMITL_CHECK_URL:-http://www.google.com/generate_204}"
KMITL_HEARTBEAT_INTERVAL="${KMITL_HEARTBEAT_INTERVAL:-60}"
KMITL_RELOGIN_INTERVAL="${KMITL_RELOGIN_INTERVAL:-32400}" # 9 hours
KMITL_INSECURE="${KMITL_INSECURE:-0}"
KMITL_DEBUG="${KMITL_DEBUG:-0}"

CURL_BASE_OPTS=(--silent --show-error --connect-timeout 5 --max-time 15 --noproxy '*')
if [[ "$KMITL_INSECURE" == "1" ]]; then
  CURL_BASE_OPTS+=(--insecure)
fi

log() {
  local level="$1"
  shift
  if [[ "$level" == "DEBUG" && "$KMITL_DEBUG" != "1" ]]; then
    return
  fi
  printf '%s [%s] [Auto-Login] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$level" "$*" >&2
}

detect_interface() {
  if [[ -n "$KMITL_INTERFACE" ]]; then
    printf '%s\n' "$KMITL_INTERFACE"
    return 0
  fi

  local iface
  iface="$(ip -4 route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')"
  if [[ -z "$iface" ]]; then
    # Fallback: first non-loopback UP interface with an IPv4 address
    iface="$(ip -4 -o addr show scope global 2>/dev/null | awk '{print $2; exit}')"
  fi

  if [[ -z "$iface" ]]; then
    return 1
  fi
  printf '%s\n' "$iface"
}

detect_ip() {
  local iface="$1"
  if [[ -n "$KMITL_IP" ]]; then
    printf '%s\n' "$KMITL_IP"
    return 0
  fi

  local ip_addr
  ip_addr="$(ip -4 -o addr show dev "$iface" scope global 2>/dev/null | awk '{split($4, a, "/"); print a[1]; exit}')"
  if [[ -z "$ip_addr" ]]; then
    return 1
  fi
  printf '%s\n' "$ip_addr"
}

detect_mac() {
  local iface="$1"
  local raw_mac="$KMITL_MAC"

  if [[ -z "$raw_mac" ]]; then
    if [[ -r "/sys/class/net/$iface/address" ]]; then
      raw_mac="$(cat "/sys/class/net/$iface/address")"
    else
      raw_mac="$(ip link show dev "$iface" 2>/dev/null | awk '/link\/ether/ {print $2; exit}')"
    fi
  fi

  if [[ -z "$raw_mac" ]]; then
    return 1
  fi

  # Strip colons/dashes and uppercase (e.g. AABBCCDDEEFF) to match RouterOS script
  printf '%s\n' "$raw_mac" | tr -d ':-' | tr '[:lower:]' '[:upper:]'
}

# Returns one of: "logged-in", "notLogin", "noInternet"
check_connection() {
  local iface
  iface="$(detect_interface)" || {
    log WARN "No active network interface found."
    printf 'noInternet\n'
    return 0
  }

  detect_ip "$iface" >/dev/null || {
    log WARN "Interface $iface has no IPv4 address yet."
    printf 'noInternet\n'
    return 0
  }

  local http_code
  http_code="$(curl "${CURL_BASE_OPTS[@]}" --output /dev/null --write-out '%{http_code}' "$KMITL_CHECK_URL" 2>/dev/null)"
  local rc=$?

  if [[ $rc -eq 0 && "$http_code" == "204" ]]; then
    printf 'logged-in\n'
    return 0
  fi

  # If check_url returned something else (e.g. 302 redirect or 200 portal page), we are not logged in
  if [[ $rc -eq 0 && "$http_code" != "000" ]]; then
    printf 'notLogin\n'
    return 0
  fi

  # If curl failed, check whether the KMITL portal itself is reachable to distinguish
  # "noInternet" (link/DNS down) from "notLogin" (internet blocked by captive portal)
  if curl "${CURL_BASE_OPTS[@]}" --output /dev/null --head "https://portal.kmitl.ac.th:19008/" 2>/dev/null; then
    printf 'notLogin\n'
  else
    log WARN "No Internet (cannot reach check URL or KMITL portal)."
    printf 'noInternet\n'
  fi
}

extract_json_message() {
  local json="$1"
  # Minimal parser matching top-level "message":"..."
  if [[ "$json" =~ \"message\"[[:space:]]*:[[:space:]]*\"([^\"]*)\" ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
  fi
}

do_login() {
  if [[ -z "$KMITL_USERNAME" || -z "$KMITL_PASSWORD" ]]; then
    log ERROR "KMITL_USERNAME or KMITL_PASSWORD is not set. Check $CONFIG_FILE."
    return 1
  fi

  local iface uaddress umac
  iface="$(detect_interface)" || {
    log ERROR "Could not detect network interface."
    return 1
  }
  uaddress="$(detect_ip "$iface")" || {
    log ERROR "Could not detect IPv4 address on interface $iface."
    return 1
  }
  umac="$(detect_mac "$iface")" || {
    log ERROR "Could not detect MAC address on interface $iface."
    return 1
  }

  log DEBUG "Logging in (iface=$iface, ip=$uaddress, mac=$umac)..."

  local response
  if ! response="$(curl "${CURL_BASE_OPTS[@]}" \
    --request POST \
    --data-urlencode "userName=$KMITL_USERNAME" \
    --data-urlencode "userPass=$KMITL_PASSWORD" \
    --data-urlencode "uaddress=$uaddress" \
    --data-urlencode "umac=$umac" \
    --data-urlencode "agreed=1" \
    --data-urlencode "acip=$KMITL_ACIP" \
    --data-urlencode "authType=1" \
    "$KMITL_LOGIN_URL")"; then
    log ERROR "Network Error - Could not connect to authentication server ($KMITL_LOGIN_URL)."
    return 1
  fi

  if [[ "$response" =~ \"success\"[[:space:]]*:[[:space:]]*true ]]; then
    log INFO "Login Successful (ip=$uaddress, iface=$iface)."
    return 0
  else
    local msg
    msg="$(extract_json_message "$response")"
    if [[ -n "$msg" ]]; then
      log ERROR "Can not login... server-msg: $msg"
    else
      log ERROR "Can not login... unexpected response: ${response:0:200}"
    fi
    return 1
  fi
}

do_heartbeat() {
  if curl "${CURL_BASE_OPTS[@]}" \
    --output /dev/null \
    --request POST \
    --data-urlencode "username=$KMITL_USERNAME" \
    --data-urlencode "os=Chrome v116.0.5845.141 on Windows 10 64-bit" \
    --data-urlencode "speed=1.29" \
    --data-urlencode "newauth=1" \
    "$KMITL_HEARTBEAT_URL" 2>/dev/null; then
    log DEBUG "HeartBeat OK."
  else
    # Matching v6 port behavior: internet check already passed, so do not re-login
    log DEBUG "HeartBeat endpoint unreachable, internet still OK. No re-login."
  fi
}

run_daemon() {
  log INFO "Starting KMITL Auto-Login daemon (heartbeat=${KMITL_HEARTBEAT_INTERVAL}s, relogin=${KMITL_RELOGIN_INTERVAL}s)."

  # Startup wait (equivalent to AutoLogin-AutoStart)
  while [[ "$(check_connection)" == "noInternet" ]]; do
    log DEBUG "Waiting for network link..."
    sleep 3
  done

  local status
  status="$(check_connection)"
  if [[ "$status" == "notLogin" ]]; then
    do_login || true
  else
    log INFO "Internet is already accessible on startup."
  fi

  local last_relogin_check
  last_relogin_check="$(date +%s)"

  while true; do
    sleep "$KMITL_HEARTBEAT_INTERVAL"

    local now elapsed
    now="$(date +%s)"
    elapsed=$((now - last_relogin_check))

    # Periodic 9-hour session check (equivalent to AutoLogin-AutoReLogin)
    if (( elapsed >= KMITL_RELOGIN_INTERVAL )); then
      log DEBUG "Checking session status (re-login interval reached)..."
      local need_login=0
      local i
      for ((i = 0; i < 10; i++)); do
        status="$(check_connection)"
        if [[ "$status" == "noInternet" ]]; then
          break
        elif [[ "$status" == "notLogin" ]]; then
          need_login=1
          break
        fi
        log DEBUG "Internet accessible. Re-checking in 1s..."
        sleep 1
      done

      if (( need_login == 1 )); then
        if do_login; then
          last_relogin_check="$(date +%s)"
        fi
      else
        log INFO "Session timeout interval reached but internet still works. Skipping login."
        last_relogin_check="$(date +%s)"
      fi
      continue
    fi

    # 1-minute Heartbeat check (equivalent to AutoLogin-Heartbeat)
    status="$(check_connection)"
    if [[ "$status" == "notLogin" ]]; then
      log WARN "Lost Connection (Heartbeat check). Retrying login..."
      if do_login; then
        last_relogin_check="$(date +%s)"
      fi
    elif [[ "$status" == "logged-in" ]]; then
      do_heartbeat
    fi
  done
}

usage() {
  cat <<'EOF'
Usage: kmitl-autologin.sh [command]

Commands:
  login    Authenticate once immediately
  check    Check current connection status (logged-in / notLogin / noInternet)
  daemon   Run continuously (startup login, 1-min heartbeat, 9-hr session check)

Environment:
  KMITL_CONFIG_FILE   Path to config file (default: /etc/kmitl-autologin.env)
EOF
}

case "${1:-daemon}" in
  login)
    do_login
    ;;
  check)
    check_connection
    ;;
  daemon)
    run_daemon
    ;;
  -h|--help|help)
    usage
    ;;
  *)
    usage >&2
    exit 1
    ;;
esac
