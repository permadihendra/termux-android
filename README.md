# termux-android — Tailscale Watchdog

Lightweight Tailscale watchdog for Termux, per `AGENT.md`.

## Layout

```
config/watchdog.conf.example   tracked defaults (copy to watchdog.conf)
config/watchdog.conf           local config, not tracked (device IP etc.)
scripts/health-check.sh  connectivity/VPN diagnostics
scripts/recovery.sh      controlled recovery
scripts/watchdog.sh      main loop (scheduled checks)
scripts/logger.sh        logging + rotation
run.sh                   start / stop / status
boot/start-watchdog.sh   Termux:Boot startup helper
```

## Usage

```
sh run.sh start
sh run.sh status
sh run.sh stop
```

Checks run at `SCHEDULE_TIMES` (default `06:00 11:00 16:00`) in `config/watchdog.conf`.

## Survive in background

`run.sh start` automatically:
- acquires `termux-wake-lock` (prevents Termux CPU suspension),
- launches the loop with `nohup` so it survives closing the session.

For reboot survival, install Termux:Boot, then:

```
mkdir -p ~/.termux/boot
cp boot/start-watchdog.sh ~/.termux/boot/
chmod +x ~/.termux/boot/start-watchdog.sh
```

Edit `APP_DIR` in that script to your clone path.

## Battery optimization

Exempt Termux from battery optimization in Android settings
(Settings > Apps > Termux > Battery > Unrestricted), otherwise Doze may
delay scheduled checks.
