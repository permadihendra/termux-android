#!/bin/sh
# recovery.sh — controlled recovery operations

. "$(dirname "$0")/logger.sh"

rish_available() {
    command -v "${RISH:-rish}" >/dev/null 2>&1
}

recover_tailscale() {
    # Safest recovery: relaunch Tailscale app via am (through rish if available)
    pkg="${TAILSCALE_PACKAGE:-com.tailscale.ipn}"
    if rish_available; then
        "${RISH:-rish}" -c "am start -n $pkg/.MainActivity" >/dev/null 2>&1
    else
        am start -n "$pkg/.MainActivity" >/dev/null 2>&1
    fi
    log INFO RECOVERY_ATTEMPTED
}

run_recovery() {
    rotate_log
    # Do not recover if internet is down
    . "$(dirname "$0")/health-check.sh"
    check_internet || { log WARN SKIP_RECOVERY_NO_INTERNET; return 1; }
    recover_tailscale
    sleep "${RETRY_DELAY:-30}"
    run_health_check
    rc=$?
    if [ "$rc" -eq 0 ]; then
        log INFO RECOVERY_SUCCESS
    else
        log WARN RECOVERY_FAILED
    fi
    return $rc
}

if [ "${0##*/}" = "recovery.sh" ]; then
    . "$(dirname "$0")/../config/watchdog.conf" 2>/dev/null
    run_recovery
    exit $?
fi
" path="/Users/920084/android-projects/termux-android/tailscale-watchdog/scripts/recovery.sh