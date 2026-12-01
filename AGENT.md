# AGENT.md — Tailscale Watchdog for Termux

## 1. Project Objective

Build a lightweight, standalone Tailscale watchdog for Android using Termux and Shizuku.

The purpose is to maintain reliable remote access to the Android device through Tailscale, including when the phone is unattended, changes networks, or experiences temporary VPN connectivity failures.

This is the first standalone Termux application. Keep it independent from the larger `termux-android` repository.

## 2. Core Requirements

- Monitor Tailscale connectivity automatically.
- Detect VPN failures and unreachable remote peers.
- Distinguish internet failures from Tailscale failures.
- Attempt recovery only when necessary.
- Use Shizuku through `rish` for Android shell operations requiring elevated shell privileges.
- Run periodically in the Termux background.
- Maintain diagnostic logs.
- Avoid unnecessary battery consumption.
- Preserve remote access whenever possible.

## 3. Technical Constraints

### Environment

- Android, non-rooted.
- Termux.
- Shizuku.
- Shizuku command-line bridge: `rish`.
- Tailscale Android application.

### Implementation

- Prefer POSIX-compatible shell scripts.
- Use Termux-provided utilities where possible.
- Keep dependencies minimal.
- Do not introduce Python, Node.js, or other runtimes unless technically justified.
- Do not require root access.
- Do not modify Tailscale application data.
- Do not depend on undocumented Android behavior without validating it.

### Important

Shizuku provides Android shell-level privileges, not unrestricted root access.

Do not assume that `rish` can directly enable or disable another application's VPN connection.

Inspect available Android commands, package activities, VPN state, and permissions before implementing recovery.

Never assume a successful application launch means the VPN tunnel has recovered.

## 4. Project Structure

Use a simple, maintainable structure:

```text
tailscale-watchdog/
├── AGENT.md
├── config/
│   └── watchdog.conf
├── scripts/
│   ├── watchdog.sh
│   ├── health-check.sh
│   ├── recovery.sh
│   └── logger.sh
├── logs/
│   └── watchdog.log
├── run.sh
└── README.md
```

Keep responsibilities separated.

- `watchdog.sh`: Main monitoring and decision loop.
- `health-check.sh`: Connectivity and VPN diagnostics.
- `recovery.sh`: Controlled recovery operations.
- `logger.sh`: Consistent logging and log rotation.
- `run.sh`: Application entry point.
- `watchdog.conf`: User-configurable parameters.

## 5. Health Monitoring

Implement independent health checks.

### A. Internet connectivity

Determine whether the underlying internet connection works.

Use multiple reliable external connectivity checks when necessary.

Do not interpret a single failed ping as proof of internet failure.

### B. VPN state

Inspect Android connectivity information to determine whether a VPN is active.

Use Android diagnostic commands through `rish` where appropriate.

### C. Tailscale interface

Check:

- Tailscale package installation.
- Application process state.
- Tailscale VPN interface.
- Assigned Tailscale IPv4 address (`100.x.x.x`).

Do not rely on process existence alone.

### D. Remote peer reachability

Test connectivity to a configured, trusted Tailscale peer, preferably the home server.

Use its Tailscale IP.

This is the most important functional test because the actual objective is remote accessibility.

Where possible, distinguish:

- Internet unavailable.
- VPN unavailable.
- VPN active but remote peer unreachable.
- Remote peer unavailable independently of the phone.

## 6. Recovery Strategy

Implement graduated recovery.

Never restart Tailscale simply because one health check fails.

### Level 0 — Healthy

- All required checks pass.
- Record successful health check.
- Take no action.

### Level 1 — Temporary failure

- Repeat failed checks.
- Wait approximately 30 seconds.
- Avoid recovery during network transitions.

### Level 2 — Confirmed Tailscale failure

- Verify internet connectivity.
- Verify VPN state.
- Attempt the safest validated recovery operation.
- Use Shizuku only when necessary.
- Recheck connectivity after recovery.

### Level 3 — Persistent failure

- Record diagnostic information.
- Apply recovery cooldown.
- Limit recovery attempts.
- Avoid infinite restart loops.
- Preserve the possibility of remote troubleshooting.

### Recovery safety rules

- Never clear Tailscale application data.
- Never uninstall or reinstall Tailscale automatically.
- Never reboot the phone automatically.
- Never repeatedly toggle VPN without verification.
- Never disable the only available remote-access mechanism without a validated recovery path.
- Do not perform recovery when the underlying internet is unavailable.

## 7. Configuration

Keep operational parameters in `config/watchdog.conf`.

Initial defaults:

```bash
CHECK_INTERVAL=900
RETRY_DELAY=30
MAX_RECOVERY_ATTEMPTS=2
RECOVERY_COOLDOWN=1800

LOG_LEVEL=INFO
LOG_MAX_SIZE=1048576

TAILSCALE_PEER_IP=""
```

Requirements:

- Allow configuration without editing scripts.
- Validate configuration values.
- Provide sensible defaults.
- Never hardcode device-specific package names or IP addresses.
- Document configurable values.

`CHECK_INTERVAL` is measured in seconds.

## 8. Logging

Maintain useful diagnostic logs.

Every entry should include:

- Timestamp.
- Health status[118;1:3u.
- Failed check.
- Recovery action.
- Recovery result.

Example:

```text
2026-12-01 20:00:00 INFO HEALTHY
2026-12-01 20:15:00 WARN PEER_UNREACHABLE
2026-12-01 20:15:30 INFO INTERNET_AVAILABLE
2026-12-01 20:15:30 WARN TAILSCALE_RECOVERY_REQUIRED
2026-12-01 20:15:45 INFO RECOVERY_SUCCESS
```

Implement basic log rotation.

Do not continuously append unlimited logs.

## 9. Background Execution

The watchdog should support:

- Manual start.
- Manual stop.
- Status inspection.
- Automatic startup after Android reboot, where supported.

Investigate Termux:Boot as the startup mechanism.

Important limitations:

- Android may suspend background processes.
- Termux needs appropriate battery exemptions.
- Shizuku availability must be checked independently.
- Shizuku wireless-debugging authorization may not survive reboot.
- Termux:Boot does not guarantee Shizuku is available.

If Shizuku is unavailable, monitoring should continue where possible, but privileged recovery must be skipped safely.

Do not create a false assumption of uninterrupted background execution.

## 10. Implementation Workflow

Follow these steps in order.

### Phase 1 — Environment inspection

Inspect:

1. Android version and device manufacturer.
2. Termux version.
3. Shizuku availability.
4. `rish` execution and permissions.
5. Tailscale package name.
6. Tailscale application activities.
7. Current VPN state.
8. Available Android shell commands.
9. Internet and peer connectivity.

Do not modify device settings automatically.

### Phase 2 — Health-check implementation

Implement independent checks.

Test each check manually before combining them.

Ensure the script produces meaningful exit codes and diagnostic messages.

### Phase 3 — Recovery implementation

Investigate supported recovery operations.

Test recovery manually with the phone physically accessible.

Verify that the VPN is genuinely restored, not merely that the application is running.

### Phase 4 — Watchdog integration

Combine health checks and recovery logic.

Implement:

- Monitoring interval.
- Retry delay.
- Recovery limits.
- Cooldown.
- Logging.
- Graceful shutdown.

### Phase 5 — Background execution

Test long-running execution in Termux.

Investigate battery optimization and Termux:Boot.

Test behavior when Shizuku becomes unavailable.

### Phase 6 — Reliability testing

Test the following scenarios:

1. Normal Wi-Fi connection.
2. Normal mobile-data connection.
3. Wi-Fi to mobile-data transition.
4. Internet temporarily unavailable.
5. Tailscale VPN disconnected.
6. Tailscale connected but peer unreachable.
7. Shizuku unavailable.
8. Tailscale application stopped.
9. Android reboot.
10. Extended unattended operation.

Document unsupported recovery scenarios honestly.

## 11. Coding Standards

- Keep scripts small and modular.
- Use clear function names.
- Quote shell variables.
- Validate external command availability.
- Handle command failures explicitly.
- Avoid unnecessary subprocesses.
- Use safe temporary files.
- Prevent multiple watchdog instances.
- Use a lock mechanism where appropriate.
- Do not suppress diagnostic errors during development.
- Never execute destructive commands without explicit justification.
- Do not assume Android commands behave identically across versions.

Prefer readable, maintainable shell code over clever one-liners.

## 12. Acceptance Criteria

The project is considered functional when:

- [ ] The watchdog runs directly in Termux.
- [ ] Health checks distinguish internet and VPN failures.
- [ ] Remote peer reachability is verified.
- [ ] False-positive recovery is minimized.
- [ ] Shizuku integration works when available.
- [ ] Recovery is verified after execution.
- [ ] Recovery loops are prevented.
- [ ] Logs are readable and rotated.
- [ ] Configuration works independently of source code.
- [ ] Background execution has been tested.
- [ ] Shizuku-unavailable behavior is safe.
- [ ] The project has clear installation and usage instructions.

## 13. Final Development Principle

Reliability is more important than aggressive recovery.

The objective is not to restart Tailscale every hour.

The objective is to maintain a working remote connection with minimal intervention, minimal resource consumption, and predictable recovery behavior.

Inspect first, implement second, validate every recovery operation, and document limitations.
