#!/bin/sh
# run.sh — entry point
BASE="$(cd "$(dirname "$0")" && pwd)"
LOCK="$BASE/logs/watchdog.lock"
PATTERN="scripts/watchdog.sh"

# List only root watchdog PIDs: exclude transient $(...) subshells that
# inherit the same command line (their parent is also a matching PID).
main_pids() {
    all=$(pgrep -f "$PATTERN" 2>/dev/null | tr '\n' ' ')
    for p in $all; do
        ppid=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
        case " $all " in
            *" $ppid "*) ;;      # parent is a watchdog -> this is a subshell
            *) echo "$p" ;;      # parent is not -> this is the root
        esac
    done
}

count_running() {
    main_pids | wc -l | tr -d ' '
}

kill_all() {
    for pid in $(main_pids); do
        kill -9 "$pid" 2>/dev/null
    done
    sleep 1
    # second pass for any stragglers
    for pid in $(main_pids); do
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
        n=$(count_running)
        if [ "$n" -ge 1 ]; then
            echo "found $n instance(s): $(main_pids | tr '\n' ' ')"
            kill_all
        fi
        rm -f "$LOCK"
        start_one
        echo "now running: $(count_running) instance(s) pid $(main_pids | tr '\n' ' ')"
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
            echo "running (1 instance, pid $(main_pids))"
        elif [ "$n" -gt 1 ]; then
            echo "ERROR: $n instances running: $(main_pids | tr '\n' ' ')"
        else
            echo stopped
        fi
        ;;
    *)
        echo "usage: $0 {start|stop|restart|status}"
        ;;
esac
