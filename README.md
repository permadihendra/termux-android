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
scripts/adb-wifi.sh      wadb commands (doctor + ADB helper)
scripts/doctor.sh        full check + auto-fix of local services
run.sh                   start / stop / status
boot/start-watchdog.sh   Termux:Boot startup helper
```

## Daily use: `wadb`

Run `wadb` with no arguments after a reboot or a network change. It checks the
whole stack and starts/restarts whatever is down:

```
$ wadb
wadb doctor (fix)
Tailscale
  [ OK ] interface up, peer 100.x.x.x reachable
Shizuku / rish
  [ OK ] rish works (uid 2000)
ADB over TCP
  [ OK ] port 5577 listening
SSH server
  [ OK ] sshd listening on 8022 (pid 12345)
Tailscale watchdog
  [ OK ] running (1 instance, pid 12346)

All good.
```

What it checks and recovers:

| Check | Recovery if down |
|---|---|
| Tailscale | relaunch the app (only when the VPN itself is down) |
| Shizuku / rish | `shizuku-start`, wait up to `SHIZUKU_WAIT` |
| ADB-over-TCP port | restart Shizuku to reopen the port |
| sshd | `service-daemon start` + `sv up sshd`, fallback `sshd` |
| watchdog | `run.sh start` |

Commands:

```
wadb                 # check + fix (same as `wadb doctor`)
wadb doctor          # check + fix
wadb check           # report only
wadb status          # report only
wadb devices         # adb devices
wadb enable|port|connect|up   # wireless ADB helpers
wadb help
```

A dead peer is reported as `[WARN]` and does **not** restart Tailscale; only a
genuinely down VPN triggers recovery. Interface checks are best-effort because
`ifconfig`/`ip` can be denied on newer Android, so peer reachability is the
authoritative test.

## Usage

```
sh run.sh start
sh run.sh status
sh run.sh stop
```

Checks run at `SCHEDULE_TIMES` (default `06:00 11:00 16:00`) in `config/watchdog.conf`.

## Install `wadb` command

```
sh install.sh
wadb help
```

`install.sh` symlinks `bin/wadb` into `$PREFIX/bin` (or `~/.local/bin`), so
`git pull` keeps it current. Uninstall with:

```
sh uninstall.sh
```

Wireless ADB commands:

```
wadb enable    # enable wireless debugging, wait, print live port
wadb port      # show current port (ADB_PORT, else discovered)
wadb connect   # adb connect to the port
wadb up        # enable + connect
wadb devices   # adb devices
wadb help
```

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
