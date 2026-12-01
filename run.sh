#!/bin/sh
# run.sh — entry point
BASE="$(cd "$(dirname "$0")" && pwd)"
case "${1:-start}" in
    start)  sh "$BASE/scripts/watchdog.sh" & echo "started (pid $!)";;
    stop)   if [ -f "$BASE/logs/watchdog.lock" ]; then kill "$(cat "$BASE/logs/watchdog.lock")" 2>/dev/null && echo stopped; rm -f "$BASE/logs/watchdog.lock"; fi;;
    status) if [ -f "$BASE/logs/watchdog.lock" ] && kill -0 "$(cat "$BASE/logs/watchdog.lock")" 2>/dev/null; then echo running; else echo stopped; fi;;
    *) echo "usage: $0 {start|stop|status}";;
esac
" path="/Users/920084/android-projects/termux-android/tailscale-watchdog/run.sh