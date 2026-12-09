#!/bin/sh
# doctor.sh — check the core remote-access services and recover what is down.
#
# Usage: doctor.sh [fix|check]
#   fix    (default) check, then start/restart anything that is down
#   check  report only, change nothing
#
# Checks: Tailscale, Shizuku/rish, ADB-over-TCP port, sshd, watchdog.

BASE="$(cd "$(dirname "$0")/.." && pwd)"
CONF="$BASE/config/watchdog.conf"
[ -f "$CONF" ] || CONF="$BASE/config/watchdog.conf.example"
. "$CONF" 2>/dev/null
. "$BASE/scripts/logger.sh"
. "$BASE/scripts/health-check.sh"

MODE="${1:-fix}"
case "$MODE" in
    fix|check) ;;
    *) echo "usage: $0 [fix|check]"; exit 2 ;;
esac

RISH="${RISH:-rish}"
ADB_PORT="${ADB_PORT:-}"
SSH_PORT="${SSH_PORT:-8022}"
SHIZUKU_WAIT="${SHIZUKU_WAIT:-30}"
SSHD_WAIT="${SSHD_WAIT:-10}"
TAILSCALE_WAIT="${TAILSCALE_WAIT:-8}"

FAIL=0
ok()    { printf '  [ OK ] %s\n' "$*"; }
fixed() { printf '  [FIX ] %s\n' "$*"; }
bad()   { printf '  [FAIL] %s\n' "$*"; FAIL=1; }
warn()  { printf '  [WARN] %s\n' "$*"; }
skip()  { printf '  [SKIP] %s\n' "$*"; }
have()  { command -v "$1" >/dev/null 2>&1; }

rish_ok()  { "$RISH" -c 'true' >/dev/null 2>&1; }
# rish prints "Entering shell..." on stdout and the command's output on stderr.
rish_out() { "$RISH" -c "$1" 2>&1 | grep -v '^Entering shell\.\.\.$' | tail -1; }

wait_secs() {
    _n=$1; shift
    _i=0
    while [ "$_i" -lt "$_n" ]; do
        "$@" >/dev/null 2>&1 && return 0
        sleep 1
        _i=$((_i + 1))
    done
    return 1
}

# --- Tailscale ------------------------------------------------------------
check_tailscale() {
    printf 'Tailscale\n'
    vpn_ok=0
    check_vpn_iface && check_tailscale_ip && vpn_ok=1
    peer_ok=0
    [ -n "${TAILSCALE_PEER_IP:-}" ] && check_peer && peer_ok=1

    if [ "$vpn_ok" -eq 1 ] && { [ -z "${TAILSCALE_PEER_IP:-}" ] || [ "$peer_ok" -eq 1 ]; }; then
        ok "interface up, peer ${TAILSCALE_PEER_IP:-none} reachable"
    elif [ "$peer_ok" -eq 1 ]; then
        # Interface inspection denied (common on newer Android) but the peer
        # is reachable, which is the functional test.
        ok "peer ${TAILSCALE_PEER_IP} reachable (interface check unavailable)"
    elif [ "$vpn_ok" -eq 1 ]; then
        # Interface is up: a dead peer is not the phone's Tailscale failing.
        warn "interface up but peer $TAILSCALE_PEER_IP unreachable (not restarting)"
    else
        if [ "$MODE" = check ]; then
            bad "Tailscale looks down (no interface/100.x and peer unreachable)"
            return 1
        fi
        if ! check_internet; then
            bad "internet down; not touching Tailscale"
            return 1
        fi
        fixed "relaunching Tailscale"
        . "$BASE/scripts/recovery.sh"
        recover_tailscale
        if wait_secs "$TAILSCALE_WAIT" check_peer; then
            ok "peer $TAILSCALE_PEER_IP reachable again"
        else
            bad "peer $TAILSCALE_PEER_IP still unreachable"
        fi
    fi
}

# --- Shizuku / rish --------------------------------------------------------
check_shizuku() {
    printf 'Shizuku / rish\n'
    if rish_ok; then
        ok "rish works (uid $(rish_out 'id -u'))"
        return 0
    fi
    if [ "$MODE" = check ]; then
        bad "rish not available (Shizuku server down)"
        return 1
    fi
    if ! have shizuku-start; then
        bad "rish down and shizuku-start is not installed"
        return 1
    fi
    fixed "starting Shizuku"
    shizuku-start >/dev/null 2>&1
    if wait_secs "$SHIZUKU_WAIT" rish_ok; then
        ok "Shizuku started (uid $(rish_out 'id -u'))"
    else
        bad "Shizuku did not start (open the app / approve the network prompt)"
    fi
}

# --- ADB over TCP ----------------------------------------------------------
adb_port_listens() {
    [ -n "$1" ] || return 1
    "$RISH" -c 'ss -tln' 2>&1 | awk '{print $4}' | sed 's/.*://' | grep -qx "$1"
}

check_adb() {
    printf 'ADB over TCP\n'
    if ! rish_ok; then
        skip "cannot verify without Shizuku"
        return 0
    fi
    prop=$(rish_out 'getprop service.adb.tcp.port')
    want="${ADB_PORT:-$prop}"
    if [ -z "$want" ]; then
        bad "no ADB port configured (set ADB_PORT or Shizuku TCP mode)"
        return 1
    fi
    if adb_port_listens "$want"; then
        ok "port $want listening"
        return 0
    fi
    if [ "$MODE" = check ]; then
        bad "port $want not listening (service.adb.tcp.port=$prop)"
        return 1
    fi
    fixed "restarting Shizuku to reopen port $want"
    shizuku-stop >/dev/null 2>&1
    sleep 1
    shizuku-start >/dev/null 2>&1
    wait_secs "$SHIZUKU_WAIT" rish_ok
    i=0
    while [ "$i" -lt "$SHIZUKU_WAIT" ]; do
        adb_port_listens "$want" && break
        sleep 1
        i=$((i + 1))
    done
    if adb_port_listens "$want"; then
        ok "port $want listening"
    else
        bad "port $want did not come back"
    fi
}

# --- sshd ------------------------------------------------------------------
sshd_listening() {
    pgrep -x sshd >/dev/null 2>&1 || return 1
    if rish_ok; then
        "$RISH" -c 'ss -tln' 2>&1 | awk '{print $4}' | sed 's/.*://' | grep -qx "$SSH_PORT" || return 1
    fi
    return 0
}

check_sshd() {
    printf 'SSH server\n'
    if sshd_listening; then
        ok "sshd listening on $SSH_PORT (pid $(pgrep -x sshd | head -1))"
        return 0
    fi
    if [ "$MODE" = check ]; then
        bad "sshd not listening on $SSH_PORT"
        return 1
    fi
    fixed "starting sshd"
    have service-daemon && service-daemon start >/dev/null 2>&1
    i=0
    while [ "$i" -lt 20 ] && ! pgrep -x runsvdir >/dev/null 2>&1; do
        sleep 0.5
        i=$((i + 1))
    done
    if have sv; then
        SVDIR="${PREFIX:-/data/data/com.termux/files/usr}/var/service" sv up sshd >/dev/null 2>&1
    fi
    if ! wait_secs "$SSHD_WAIT" sshd_listening; then
        if have sshd; then
            nohup sshd >/dev/null 2>&1 &
            wait_secs 3 sshd_listening
        fi
    fi
    if sshd_listening; then
        ok "sshd started"
    else
        bad "sshd did not start"
    fi
}

# --- watchdog --------------------------------------------------------------
check_watchdog() {
    printf 'Tailscale watchdog\n'
    st=$(sh "$BASE/run.sh" status 2>/dev/null)
    case "$st" in
        running*)
            ok "$st"
            return 0
            ;;
    esac
    if [ "$MODE" = check ]; then
        bad "watchdog: ${st:-unknown}"
        return 1
    fi
    fixed "starting watchdog"
    sh "$BASE/run.sh" start >/dev/null 2>&1
    st=$(sh "$BASE/run.sh" status 2>/dev/null)
    case "$st" in
        running*) ok "$st" ;;
        *) bad "watchdog: ${st:-failed to start}" ;;
    esac
}

# --- run -------------------------------------------------------------------
printf 'wadb doctor (%s)\n' "$MODE"
check_tailscale
check_shizuku
check_adb
check_sshd
check_watchdog
printf '\n'
if [ "$FAIL" -eq 0 ]; then
    echo "All good."
else
    echo "Some checks failed."
fi
exit "$FAIL"
