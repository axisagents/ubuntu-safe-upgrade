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

## Use something else when

- the machine doesn't use apt and systemd. Only Ubuntu 24.04 has been tested.
- the user wants the problem repaired. These tools report problems and don't fix them. For a system that already broke, follow [the README's recovery steps](README.md#if-a-reboot-already-went-wrong).
- the user wants unattended upgrades. `safe-upgrade` needs a person to confirm, and `preflight` expects automatic upgrades to be off.

## Get it

`preflight` runs from the clone and changes nothing, so start there. Ask the user
before running `install.sh`, which writes to `/usr/local/bin` and `/etc`.

```bash
git clone https://github.com/axisagents/ubuntu-safe-upgrade.git
cd ubuntu-safe-upgrade
SAFE_UPGRADE_CONF=./etc/safe-upgrade.conf bin/preflight
```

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
- Exit 0 alone doesn't make a reboot safe after a kernel upgrade. See the known gap below.
- Never answer the `safe-upgrade` confirmation for the user, and never set `SKIP_SNAPSHOT=1` without their explicit OK.
- Switch a failing check off (`CHECK_*=0`) only when the user agrees the check does not apply to their machine. Turning off a check to make `preflight` pass hides the problem.
- `/etc/safe-upgrade.conf` runs as root. Do not write untrusted content into it.
- Read-only by default: `preflight` changes nothing; `safe-upgrade`, `install.sh`, `uninstall.sh` change the system.

## Known gap: `preflight` checks the running kernel, not the next one

The driver and boot-image checks use `uname -r`. If an upgrade has just installed
a newer kernel, `preflight` can exit 0 while that new kernel has no WiFi or NVIDIA
module. Before saying a reboot is safe, compare the two kernels:

```bash
uname -r
NEW=$(ls /boot/vmlinuz-* | sort -V | tail -1 | sed 's|^/boot/vmlinuz-||'); echo "$NEW"
```

If they differ, check that the drivers exist for the new kernel. Use the driver
names this machine needs, for example:

```bash
modinfo -k "$NEW" iwlwifi >/dev/null && echo "WiFi driver present"
modinfo -k "$NEW" nvidia  >/dev/null && echo "NVIDIA driver present"
```

If one is missing, don't recommend a reboot. These commands only read. GRUB
normally boots the newest kernel, but a custom default can change that.

## Code conventions

- Plain bash, `set -u`, no dependencies beyond coreutils/apt/systemd. Optional: timeshift, nvidia-smi, nmcli, ufw.
- Every check in `bin/preflight` is `if on CHECK_NAME; then ... fi`, with a default near the top of the script and an entry in `etc/safe-upgrade.conf` and the README table. Add all three when adding a check.
- `ok` / `warn` / `fail` helpers print results; only `fail` changes the exit code.
