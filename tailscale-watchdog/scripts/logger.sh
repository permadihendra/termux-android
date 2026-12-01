#!/bin/sh
# logger.sh — consistent logging and basic rotation

LOG_DIR="$(cd "$(dirname "$0")/.." && pwd)/logs"
LOG_FILE="$LOG_DIR/watchdog.log"

log() {
    level="$1"; shift
    msg="$*"
    ts="$(date '+%Y-%m-%d %H:%M:%S')"
    printf '%s %s %s\n' "$ts" "$level" "$msg" >> "$LOG_FILE"
}

rotate_log() {
    [ -f "$LOG_FILE" ] || return 0
    size=$(wc -c < "$LOG_FILE" 2>/dev/null || echo 0)
    if [ "$size" -gt "${LOG_MAX_SIZE:-1048576}" ]; then
        mv "$LOG_FILE" "$LOG_FILE.1"
        : > "$LOG_FILE"
    fi
}
" path="/Users/920084/android-projects/termux-android/tailscale-watchdog/scripts/logger.sh