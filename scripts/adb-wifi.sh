#!/bin/sh
# adb-wifi.sh — enable / discover / connect wireless ADB (non-rooted).
# Uses rish (Shizuku shell) to toggle wireless debugging when available,
# then discovers the random connect port and connects the local adb client.
#
# Subcommands: enable | port | connect | status

BASE="$(cd "$(dirname "$0")/.." && pwd)"
BASE="$(cd "$(dirname "$0")/.." && pwd)"
CONF="$BASE/config/watchdog.conf"
[ -f "$CONF" ] || CONF="$BASE/config/watchdog.conf.example"
. "$CONF"
. "$BASE/scripts/logger.sh" 2>/dev/null

ADB_HOST="${ADB_HOST:-127.0.0.1}"
ADB_PORT="${ADB_PORT:-}"          # manual override; otherwise auto-discover

have() { command -v "$1" >/dev/null 2>&1; }

log_msg() { have log && log "$@" || echo "$@" >&2; }

# --- Enable wireless debugging via Shizuku/rish (only works when Shizuku is up)
enable_wireless_debug() {
    if ! have "${RISH:-rish}"; then
        echo "ERROR: rish not available (Shizuku not running?)" >&2
        return 1
    fi
    "${RISH:-rish}" -c "settings put global adb_wifi_enabled 1" >/dev/null 2>&1
    # Give adbd time to (re)start and publish its port.
    sleep 3
    return 0
}

# --- Discover the _adb-tls-connect port
discover_port() {
    if [ -n "$ADB_PORT" ]; then
        echo "$ADB_PORT"
        return 0
    fi

    # 1) adb mDNS discovery (most reliable, needs android-tools/adb)
    if have adb; then
        port=$(adb mdns services 2>/dev/null \
            | grep '_adb-tls-connect' \
            | grep -oE '[0-9]+$' | head -n 1)
        if [ -n "$port" ]; then
            echo "$port"
            return 0
        fi
    fi

    # 2) property hint (legacy tcpip mode only)
    port=$(getprop service.adb.tcp.port 2>/dev/null | tr -d '\r')
    if [ -n "$port" ]; then
        echo "$port"
        return 0
    fi

    # 3) best-effort: LISTEN sockets seen by ss (validate on-device)
    if have ss; then
        port=$(ss -tln 2>/dev/null | awk 'NR>1 {print $4}' \
            | sed 's/.*://' | sort -u \
            | while read -r p; do
                  [ "$p" -ge 30000 ] 2>/dev/null && echo "$p" && break
              done)
        if [ -n "$port" ]; then
            echo "$port"
            return 0
        fi
    fi

    return 1
}

connect_adb() {
    if ! have adb; then
        echo "ERROR: adb not installed (pkg install android-tools)" >&2
        return 1
    fi
    port=$(discover_port) || { echo "ERROR: could not discover ADB port" >&2; return 1; }
    if adb connect "$ADB_HOST:$port" >/dev/null 2>&1; then
        echo "connected $ADB_HOST:$port"
        log_msg INFO "ADB_CONNECTED port=$port"
        return 0
    fi
    echo "ERROR: adb connect $ADB_HOST:$port failed" >&2
    log_msg WARN "ADB_CONNECT_FAILED port=$port"
    return 1
}

status_adb() {
    have adb || { echo "adb not installed"; return 1; }
    adb devices 2>/dev/null
}

case "${1:-}" in
    enable)  enable_wireless_debug;;
    port)    discover_port;;
    connect) connect_adb;;
    status)  status_adb;;
    *)
        echo "usage: $0 {enable|port|connect|status}"
        exit 1
        ;;
esac
