#!/bin/sh
# adb-wifi.sh — enable / discover / connect wireless ADB (non-rooted).
# Uses rish (Shizuku shell) to toggle wireless debugging and read its port.
#
# Subcommands: enable | port | connect | up | status

BASE="$(cd "$(dirname "$0")/.." && pwd)"
DOCTOR="$BASE/scripts/doctor.sh"
CONF="$BASE/config/watchdog.conf"
[ -f "$CONF" ] || CONF="$BASE/config/watchdog.conf.example"
. "$CONF" 2>/dev/null
. "$BASE/scripts/logger.sh" 2>/dev/null

ADB_HOST="${ADB_HOST:-127.0.0.1}"
ADB_PORT="${ADB_PORT:-}"
RISH="${RISH:-rish}"

have() { command -v "$1" >/dev/null 2>&1; }
log_msg() { have log && log "$@" || echo "$@" >&2; }
rsh() { "$RISH" -c "$*" 2>/dev/null; }

# Ports we know are not wireless-adb (local adb server, vnc, ssh).
EXCLUDE_PORTS="${EXCLUDE_PORTS:-5037 5800 5900 8022}"

port_from_logcat() {
    have "$RISH" || return 1
    p=$(rsh "logcat -d -s AdbDebuggingManager" \
        | grep 'tls port=' | tail -n 1 \
        | sed 's/.*tls port=//' | tr -dc '0-9')
    [ -n "$p" ] && echo "$p" && return 0
    return 1
}

is_excluded() {
    for e in $EXCLUDE_PORTS; do [ "$1" = "$e" ] && return 0; done
    return 1
}

# Is a port currently listening (per live ss)?
is_listening() {
    rsh "ss -tln" | awk '{print $4}' | sed 's/.*://' | grep -qx "$1"
}

ports_from_ss() {
    have "$RISH" || return 1
    rsh "ss -tln" | awk 'NR>1 {print $4}' \
        | sed 's/.*://' | grep -E '^[0-9]+$' | sort -n -u
}

ports_from_proc() {
    have "$RISH" || return 1
    rsh "cat /proc/net/tcp /proc/net/tcp6" \
        | awk '$4=="0A"{split($2,a,":"); if (a[1] ~ /^0+$/) print a[2]}' \
        | while read -r h; do echo $((0x$h)); done | sort -n -u
}

# Pick the most likely candidate: not excluded, prefer ephemeral >=30000.
pick_port() {
    filtered=$(printf '%s\n' "$1" | while read -r p; do
        [ -n "$p" ] || continue
        is_excluded "$p" || echo "$p"
    done)
    eph=$(printf '%s\n' "$filtered" | awk '$1>=30000' | sort -n | tail -n 1)
    [ -n "$eph" ] && { echo "$eph"; return 0; }
    last=$(printf '%s\n' "$filtered" | grep -E '^[0-9]+$' | sort -n | tail -n 1)
    [ -n "$last" ] && { echo "$last"; return 0; }
    return 1
}

discover_port() {
    [ -n "$ADB_PORT" ] && { echo "$ADB_PORT"; return 0; }

    # Prefer a logcat port that is actually listening right now.
    lp=$(port_from_logcat)
    if [ -n "$lp" ] && is_listening "$lp"; then echo "$lp"; return 0; fi

    p=$(pick_port "$(ports_from_ss)"); [ -n "$p" ] && { echo "$p"; return 0; }
    p=$(pick_port "$(ports_from_proc)"); [ -n "$p" ] && { echo "$p"; return 0; }
    [ -n "$lp" ] && { echo "$lp"; return 0; }
    return 1
}

# Wait up to ~20s for a listening port.
wait_for_port() {
    i=0
    while [ "$i" -lt 10 ]; do
        p=$(discover_port)
        [ -n "$p" ] && { echo "$p"; return 0; }
        sleep 2
        i=$((i + 1))
    done
    return 1
}

enable_wireless_debug() {
    if ! have "$RISH"; then
        echo "ERROR: rish not available (Shizuku not running?)" >&2
        return 1
    fi
    rsh "settings put global adb_wifi_enabled 1" >/dev/null 2>&1
    port=$(wait_for_port)
    if [ -n "$port" ]; then
        echo "wireless debugging on, port $port"
        return 0
    fi
    echo "WARN: enabled flag set, but no listening port found" >&2
    return 1
}

connect_adb() {
    have adb || { echo "ERROR: adb not installed (pkg install android-tools)" >&2; return 1; }
    port=$1
    [ -n "$port" ] || port=$(discover_port)
    [ -n "$port" ] || { echo "ERROR: could not discover ADB port" >&2; return 1; }
    echo "ADB port: $port"

    out=$(adb connect "$ADB_HOST:$port" 2>&1)
    rc=$?
    if [ "$rc" -ge 128 ] && [ -z "$out" ]; then
        echo "ERROR: adb crashed (signal $((rc - 128))); reinstall android-tools" >&2
        return 1
    fi
    case "$out" in
        *"connected to"*) ;;
        *) [ -n "$out" ] && echo "$out" >&2 ;;
    esac
    if adb devices 2>/dev/null | grep -q "$ADB_HOST:$port[[:space:]].*device"; then
        echo "connected $ADB_HOST:$port"
        log_msg INFO "ADB_CONNECTED port=$port"
        return 0
    fi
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

usage() {
    cat <<'EOF'
wadb — remote-access doctor + wireless ADB helper (non-rooted)

Usage: wadb [command]

Commands:
  (none)    Full check and auto-fix: Tailscale, Shizuku/rish, ADB port,
            sshd, watchdog. Use this after a reboot or network change.
  doctor    Same as no command (check + fix)
  check     Report only, change nothing
  status    Same as check
  devices   Show `adb devices`
  enable    Enable wireless debugging, wait for the port, print it
  port      Show the current ADB port (configured, else discovered)
  connect   Connect the local adb client to the ADB port
  up        enable + connect in one shot
  help      Show this help

Configure via config/watchdog.conf (ADB_HOST, ADB_PORT, RISH, SSH_PORT,
SHIZUKU_WAIT, SSHD_WAIT, TAILSCALE_WAIT).
EOF
}

case "${1:-}" in
    ""|doctor|fix) sh "$DOCTOR" fix;;
    check|status)  sh "$DOCTOR" check;;
    devices)       status_adb;;
    enable)        enable_wireless_debug;;
    port)          discover_port;;
    connect)       connect_adb;;
    up)
        port=$(enable_wireless_debug | sed -n 's/.*port \([0-9]*\).*/\1/p')
        connect_adb "$port"
        ;;
    help|-h|--help) usage;;
    *) usage; exit 1;;
esac
