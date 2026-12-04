#!/bin/sh
# adb-wifi.sh — enable / discover / connect wireless ADB (non-rooted).
# Uses rish (Shizuku shell) to toggle wireless debugging when available, then
# discovers the random connect port and connects the local adb client.
#
# Port discovery order:
#   1) ADB_PORT override from config
#   2) service.adb.tcp.port property
#   3) probe all-interface LISTEN sockets from /proc/net/tcp[6] via adb connect
#
# Subcommands: enable | port | connect | status

BASE="$(cd "$(dirname "$0")/.." && pwd)"
CONF="$BASE/config/watchdog.conf"
[ -f "$CONF" ] || CONF="$BASE/config/watchdog.conf.example"
. "$CONF" 2>/dev/null
. "$BASE/scripts/logger.sh" 2>/dev/null

ADB_HOST="${ADB_HOST:-127.0.0.1}"
ADB_PORT="${ADB_PORT:-}"

have() { command -v "$1" >/dev/null 2>&1; }
log_msg() { have log && log "$@" || echo "$@" >&2; }

enable_wireless_debug() {
    if ! have "${RISH:-rish}"; then
        echo "ERROR: rish not available (Shizuku not running?)" >&2
        return 1
    fi
    "${RISH:-rish}" -c "settings put global adb_wifi_enabled 1" >/dev/null 2>&1
    sleep 3
    return 0
}

# Print decimal ports of LISTEN sockets. Prefer sockets bound to all
# interfaces (adbd wireless binds wildcard), fall back to all listeners.
candidate_ports() {
    if [ -r /proc/net/tcp ]; then
        awk '$4=="0A"{split($2,a,":"); if (a[1] ~ /^0+$/) print a[2]}' \
            /proc/net/tcp /proc/net/tcp6 2>/dev/null \
            | while read -r h; do echo $((0x$h)); done \
            | sort -n -u
    fi
}

all_listen_ports() {
    awk '$4=="0A"{split($2,a,":"); print a[2]}' /proc/net/tcp /proc/net/tcp6 2>/dev/null \
        | while read -r h; do echo $((0x$h)); done \
        | sort -n -u
}

probe() {
    p="$1"
    if have timeout; then
        out=$(timeout 3 adb connect "$ADB_HOST:$p" 2>&1)
    else
        out=$(adb connect "$ADB_HOST:$p" 2>&1)
    fi
    case "$out" in
        *"connected to"*)
            echo "$p"; return 0 ;;
        *"authenticate"*|*"unauthorized"*|*"pair"*|*"failed to authenticate"*)
            echo "NEEDS_PAIRING:$p" >&2
            echo "$p"; return 0 ;;
        *)
            adb disconnect "$ADB_HOST:$p" >/dev/null 2>&1
            return 1 ;;
    esac
}

discover_port() {
    if [ -n "$ADB_PORT" ]; then echo "$ADB_PORT"; return 0; fi

    p=$(getprop service.adb.tcp.port 2>/dev/null | tr -d '\r')
    [ -n "$p" ] && { echo "$p"; return 0; }

    have adb || return 1

    # First pass: wildcard-bound listeners (most likely adbd).
    for p in $(candidate_ports); do
        r=$(probe "$p") && { echo "$r"; return 0; }
    done
    # Second pass: any listener.
    for p in $(all_listen_ports); do
        r=$(probe "$p") && { echo "$r"; return 0; }
    done
    return 1
}

connect_adb() {
    have adb || { echo "ERROR: adb not installed (pkg install android-tools)" >&2; return 1; }
    port=$(discover_port) || { echo "ERROR: could not discover ADB port" >&2; return 1; }
    echo "ADB port: $port"
    if adb devices 2>/dev/null | grep -q "$ADB_HOST:$port[[:space:]].*device"; then
        echo "already connected $ADB_HOST:$port"
    else
        adb connect "$ADB_HOST:$port" >/dev/null 2>&1
        echo "connected $ADB_HOST:$port"
    fi
    log_msg INFO "ADB_CONNECTED port=$port"
    return 0
}

status_adb() { have adb && adb devices 2>/dev/null; }

case "${1:-}" in
    enable)  enable_wireless_debug;;
    port)    discover_port;;
    connect) connect_adb;;
    status)  status_adb;;
    *) echo "usage: $0 {enable|port|connect|status}"; exit 1;;
esac
