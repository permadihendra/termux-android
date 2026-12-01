#!/bin/sh
# health-check.sh — connectivity and VPN diagnostics
# Returns exit codes: 0 healthy, 1 internet down, 2 vpn down, 3 peer unreachable

. "$(dirname "$0")/logger.sh"

check_internet() {
    for host in 1.1.1.1 8.8.8.8; do
        if ping -c 1 -W 3 "$host" >/dev/null 2>&1; then
            return 0
        fi
    done
    return 1
}

check_vpn_iface() {
    # Best-effort: look for tun interface
    if ifconfig 2>/dev/null | grep -q "tun"; then
        return 0
    fi
    ip link show 2>/dev/null | grep -q "tun" && return 0
    return 1
}

check_tailscale_ip() {
    # Look for 100.x address on interfaces
    if ifconfig 2>/dev/null | grep -qE '100\.[0-9]+\.[0-9]+\.[0-9]+'; then
        return 0
    fi
    ip addr 2>/dev/null | grep -qE '100\.[0-9]+\.[0-9]+\.[0-9]+' && return 0
    return 1
}

check_peer() {
    [ -n "$TAILSCALE_PEER_IP" ] || return 0
    ping -c 1 -W 3 "$TAILSCALE_PEER_IP" >/dev/null 2>&1
}

run_health_check() {
    rotate_log
    if ! check_internet; then
        log WARN INTERNET_UNAVAILABLE
        return 1
    fi
    if ! check_vpn_iface || ! check_tailscale_ip; then
        log WARN VPN_UNAVAILABLE
        return 2
    fi
    if ! check_peer; then
        log WARN PEER_UNREACHABLE
        return 3
    fi
    log INFO HEALTHY
    return 0
}

# Allow sourcing or direct execution
if [ "${0##*/}" = "health-check.sh" ]; then
    . "$(dirname "$0")/../config/watchdog.conf" 2>/dev/null
    run_health_check
    exit $?
fi
" path="/Users/920084/android-projects/termux-android/tailscale-watchdog/scripts/health-check.sh