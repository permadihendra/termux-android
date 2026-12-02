#!/bin/sh
# run.sh — entry point
BASE="$(cd "$(dirname "$0")" && pwd)"
LOCK="$BASE/logs/watchdog.lock"

is_running() {
    [ -f "$LOCK" ] && kill -0 "$(cat "$LOCK")" 2>/dev/null
}

case "${1:-start}" in
    start)
        if is_running; then
            echo "already running (pid $(cat "$LOCK"))"
            exit 0
        fi
        # Keep Termux alive in background (prevents CPU suspension / Doze).
        command -v termux-wake-lock >/dev/null 2>&1 && termux-wake-lock
        # Detach so the loop survives closing the Termux session.
        nohup sh "$BASE/scripts/watchdog.sh" >/dev/null 2>&1 &
        echo "started (pid $!)"
        ;;
    stop)
        if is_running; then
            kill "$(cat "$LOCK")" 2>/dev/null && echo stopped
        else
            echo "not running"
        fi
        rm -f "$LOCK"
        command -v termux-wake-unlock >/dev/null 2>&1 && termux-wake-unlock
        ;;
    status)
        if is_running; then echo "running (pid $(cat "$LOCK"))"; else echo stopped; fi
        ;;
    *)
        echo "usage: $0 {start|stop|status}"
        ;;
esac
