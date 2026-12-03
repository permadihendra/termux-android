#!/bin/sh
# run.sh — entry point
BASE="$(cd "$(dirname "$0")" && pwd)"
LOCK="$BASE/logs/watchdog.lock"
PATTERN="scripts/watchdog.sh"

count_running() {
    pgrep -f "$PATTERN" 2>/dev/null | wc -l | tr -d ' '
}

start_one() {
    # Keep Termux alive in background (prevents CPU suspension / Doze).
    command -v termux-wake-lock >/dev/null 2>&1 && termux-wake-lock
    # Detach so the loop survives closing the Termux session.
    nohup sh "$BASE/scripts/watchdog.sh" >/dev/null 2>&1 &
    echo "started (pid $!)"
}

case "${1:-start}" in
    start)
        n=$(count_running)
        if [ "$n" -ge 1 ]; then
            # Guarantee a single instance: clear any stray/old duplicates.
            echo "found $n running instance(s); cleaning up"
            pkill -f "$PATTERN" 2>/dev/null
            sleep 1
        fi
        rm -f "$LOCK"
        start_one
        ;;
    stop)
        pkill -f "$PATTERN" 2>/dev/null
        rm -f "$LOCK"
        command -v termux-wake-unlock >/dev/null 2>&1 && termux-wake-unlock
        echo stopped
        ;;
    restart)
        "$0" stop
        sleep 1
        "$0" start
        ;;
    status)
        n=$(count_running)
        if [ "$n" -eq 1 ]; then
            echo "running (1 instance, pid $(pgrep -f "$PATTERN" 2>/dev/null))"
        elif [ "$n" -gt 1 ]; then
            echo "ERROR: $n instances running: $(pgrep -f "$PATTERN" 2>/dev/null | tr '\n' ' ')"
        else
            echo stopped
        fi
        ;;
    *)
        echo "usage: $0 {start|stop|restart|status}"
        ;;
esac
