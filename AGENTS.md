# AGENTS.md — ubuntu-safe-upgrade

Notes for AI coding agents (Claude Code, Codex, Cursor, Hermes, ...) working on or with this repo.

## What this is

Bash guard rails for apt upgrades on Ubuntu, focused on NVIDIA + kernel breakage:
`bin/preflight` (checks), `bin/safe-upgrade` (guarded `apt full-upgrade`), `bin/health-watch` (daily drift check).
Config: `etc/safe-upgrade.conf`, installed to `/etc/safe-upgrade.conf`, sourced as bash.

## Use it when the user says

- "no WiFi after kernel update", "iwlwifi missing", "linux-modules-extra missing"
- "NVIDIA driver broke after upgrade", "black screen after update", "two nvidia drivers installed"
- "is it safe to reboot?", "upgrade my system safely", "unattended-upgrades came back"

## Commands

| Task | Command | Notes |
|---|---|---|
| Check before reboot/upgrade | `preflight` | exit 0 OK, 1 blockers, 2 unsafe config. Root/passwordless sudo gives full results |
| Test a config without installing | `SAFE_UPGRADE_CONF=./my.conf bin/preflight` | root requires the file to be root-owned and not group/world-writable |
| Upgrade | `safe-upgrade` | **interactive**: asks `[y/N]` before snapshot + upgrade |
| Last daily result | `cat /var/lib/health-watch/status` | log: `/var/log/health-watch.log` |
| Install | `sudo ./install.sh [--timer] [--autosnap]` | overwrites same-named files in `/usr/local/bin` |
| Syntax check | `for f in bin/* *.sh; do bash -n "$f"; done` | run `shellcheck` too if available |

## Rules for agents

- Never reboot, or tell the user to reboot, while `preflight` exits 1.
- Never answer the `safe-upgrade` confirmation for the user, and never set `SKIP_SNAPSHOT=1` without their explicit OK.
- Switch a failing check off (`CHECK_*=0`) only when the user agrees the check does not apply to their machine. Turning off a check to make `preflight` pass hides the problem.
- `/etc/safe-upgrade.conf` runs as root. Do not write untrusted content into it.
- Read-only by default: `preflight` changes nothing; `safe-upgrade`, `install.sh`, `uninstall.sh` change the system.

## Code conventions

- Plain bash, `set -u`, no dependencies beyond coreutils/apt/systemd. Optional: timeshift, nvidia-smi, nmcli, ufw.
- Every check in `bin/preflight` is `if on CHECK_NAME; then ... fi`, with a default near the top of the script and an entry in `etc/safe-upgrade.conf` and the README table. Add all three when adding a check.
- `ok` / `warn` / `fail` helpers print results; only `fail` changes the exit code.
