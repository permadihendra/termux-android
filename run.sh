#!/bin/sh
# run.sh — entry point
BASE="$(cd "$(dirname "$0")" && pwd)"
LOCK="$BASE/logs/watchdog.lock"
PATTERN="scripts/watchdog.sh"

pids() {
    pgrep -f "$PATTERN" 2>/dev/null
}

count_running() {
    pids | wc -l | tr -d ' '
}

kill_all() {
    # Kill every matching PID explicitly (pkill is unreliable on some builds).
    for pid in $(pids); do
        kill -9 "$pid" 2>/dev/null
    done
    sleep 1
    # Second pass for anything that ignored TERM or respawned.
    for pid in $(pids); do
        kill -9 "$pid" 2>/dev/null
    done
    sleep 1
}

start_one() {
    command -v termux-wake-lock >/dev/null 2>&1 && termux-wake-lock
    nohup sh "$BASE/scripts/watchdog.sh" >/dev/null 2>&1 &
    echo "started (pid $!)"
}

case "${1:-start}" in
    start)
        # Chain: inspect status, clear any existing instances, then start one.
        n=$(count_running)
        if [ "$n" -ge 1 ]; then
            echo "found $n instance(s): $(pids | tr '\n' ' ')"
            kill_all
        fi
        rm -f "$LOCK"
        start_one
        echo "now running: $(count_running) instance(s) pid $(pids | tr '\n' ' ')"
        ;;
    stop)
        kill_all
        rm -f "$LOCK"
        command -v termux-wake-unlock >/dev/null 2>&1 && termux-wake-unlock
        echo "stopped (remaining: $(count_running))"
        ;;
    restart)
        "$0" stop
        "$0" start
        ;;
    status)
        n=$(count_running)
        if [ "$n" -eq 1 ]; then
            echo "running (1 instance, pid $(pids))"
        elif [ "$n" -gt 1 ]; then
            echo "ERROR: $n instances running: $(pids | tr '\n' ' ')"
        else
            echo stopped
        fi
        ;;
    *)
        echo "usage: $0 {start|stop|restart|status}"
        ;;
esac
