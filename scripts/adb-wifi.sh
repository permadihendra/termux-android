#!/bin/sh
# adb-wifi.sh — enable / discover / connect wireless ADB (non-rooted).
# Uses rish (Shizuku shell) to toggle wireless debugging and read its port.
#
# Port discovery order:
#   1) ADB_PORT override from config
#   2) AdbDebuggingManager logcat: "Received tls port=NNNNN"  (authoritative)
#   3) rish `ss -tln`: wildcard LISTEN ports, excluding known local services
#   4) rish `cat /proc/net/tcp[6]`: wildcard LISTEN ports
#
# Subcommands: enable | port | connect | status

BASE="$(cd "$(dirname "$0")/.." && pwd)"
CONF="$BASE/config/watchdog.conf"
[ -f "$CONF" ] || CONF="$BASE/config/watchdog.conf.example"
. "$CONF" 2>/dev/null
. "$BASE/scripts/logger.sh" 2>/dev/null

ADB_HOST="${ADB_HOST:-127.0.0.1}"
ADB_PORT="${ADB_PORT:-}"
RISH="${RISH:-rish}"

have() { command -v "$1" >/dev/null 2>&1; }
log_msg() { have log && log "$@" || echo "$@" >&2; }
rish() { "$RISH" -c "$*" 2>/dev/null; }

# Ports we know are not wireless-adb (vnc, ssh, local adb server, etc.)
EXCLUDE_PORTS="${EXCLUDE_PORTS:-5037 5800 5900 8022}"

enable_wireless_debug() {
    if ! have "$RISH"; then
        echo "ERROR: rish not available (Shizuku not running?)" >&2
        return 1
    fi
    rish "settings put global adb_wifi_enabled 1" >/dev/null 2>&1
    sleep 3
}

port_from_logcat() {
    have "$RISH" || return 1
    p=$(rish "logcat -d -s AdbDebuggingManager" \
        | grep 'tls port=' | tail -n 1 \
        | sed 's/.*tls port=//' | tr -dc '0-9')
    [ -n "$p" ] && echo "$p" && return 0
    return 1
}

is_excluded() {
    for e in $EXCLUDE_PORTS; do [ "$1" = "$e" ] && return 0; done
    return 1
}

probe() {
    p="$1"
    if have timeout; then
        out=$(timeout 3 adb connect "$ADB_HOST:$p" 2>&1)
    else
        out=$(adb connect "$ADB_HOST:$p" 2>&1)
    fi
    case "$out" in
        *"connected to"*) echo "$p"; return 0 ;;
        *"authenticate"*|*"unauthorized"*|*"pair"*)
            echo "NEEDS_PAIRING:$p" >&2; echo "$p"; return 0 ;;
        *) adb disconnect "$ADB_HOST:$p" >/dev/null 2>&1; return 1 ;;
    esac
}

# Probe candidate ports from a "port per line" stream.
probe_stream() {
    for p in $1; do
        is_excluded "$p" && continue
        r=$(probe "$p") && { echo "$r"; return 0; }
    done
    return 1
}

ports_from_ss() {
    have "$RISH" || return 1
    rish "ss -tln" | awk 'NR>1 {print $4}' \
        | sed 's/.*://' | grep -E '^[0-9]+$' | sort -n -u
}

ports_from_proc() {
    have "$RISH" || return 1
    rish "cat /proc/net/tcp /proc/net/tcp6" \
        | awk '$4=="0A"{split($2,a,":"); if (a[1] ~ /^0+$/) print a[2]}' \
        | while read -r h; do echo $((0x$h)); done | sort -n -u
}

discover_port() {
    [ -n "$ADB_PORT" ] && { echo "$ADB_PORT"; return 0; }
    have adb || return 1

    # 1) authoritative: logcat
    p=$(port_from_logcat)
    [ -n "$p" ] && { echo "$p"; return 0; }

    # 2) probe ss listeners
    p=$(probe_stream "$(ports_from_ss)")
    [ -n "$p" ] && { echo "$p"; return 0; }

    # 3) probe /proc listeners
    p=$(probe_stream "$(ports_from_proc)")
    [ -n "$p" ] && { echo "$p"; return 0; }

    return 1
}

connect_adb() {
    have adb || { echo "ERROR: adb not installed (pkg install android-tools)" >&2; return 1; }
    port=$(discover_port) || { echo "ERROR: could not discover ADB port" >&2; return 1; }
    echo "ADB port: $port"
    adb connect "$ADB_HOST:$port" >/dev/null 2>&1
    if adb devices 2>/dev/null | grep -q "$ADB_HOST:$port[[:space:]].*device"; then
        echo "connected $ADB_HOST:$port"
        log_msg INFO "ADB_CONNECTED port=$port"
        return 0
    fi
    # Port known but not authorized yet.
    if adb devices 2>/dev/null | grep -q "$ADB_HOST:$port"; then
        echo "port $port reachable but not authorized (pairing required)" >&2
        log_msg WARN "ADB_NEEDS_PAIRING port=$port"
        return 1
    fi
    echo "ERROR: adb connect $ADB_HOST:$port failed" >&2
    log_msg WARN "ADB_CONNECT_FAILED port=$port"
    return 1
}

status_adb() { have adb && adb devices 2>/dev/null; }

case "${1:-}" in
    enable)  enable_wireless_debug;;
    port)    discover_port;;
    connect) connect_adb;;
    status)  status_adb;;
    *) echo "usage: $0 {enable|port|connect|status}"; exit 1;;
esac
