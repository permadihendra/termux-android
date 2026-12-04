#!/bin/sh
# run.sh — entry point
BASE="$(cd "$(dirname "$0")" && pwd)"
LOCK="$BASE/logs/watchdog.lock"
PATTERN="scripts/watchdog.sh"

check_config() {
    CONF="$BASE/config/watchdog.conf"
    if [ ! -f "$CONF" ]; then
        if [ -f "$BASE/config/watchdog.conf.example" ]; then
            cp "$BASE/config/watchdog.conf.example" "$CONF"
            echo "created config/watchdog.conf from example"
        else
            echo "ERROR: config/watchdog.conf and .example both missing"
            return 1
        fi
    fi
    . "$CONF"
    if [ -z "${TAILSCALE_PEER_IP:-}" ]; then
        echo "ERROR: TAILSCALE_PEER_IP is not set in config/watchdog.conf"
        echo "       Set it to your trusted peer's 100.x.x.x address."
        return 1
    fi
    if [ "${TAILSCALE_PEER_IP#100.}" = "$TAILSCALE_PEER_IP" ]; then
        echo "WARN: TAILSCALE_PEER_IP='$TAILSCALE_PEER_IP' does not look like a Tailscale 100.x address"
    fi
    return 0
}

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
        check_config || exit 1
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
        check_config || exit 1
        sh "$BASE/run.sh" stop
        sh "$BASE/run.sh" start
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
