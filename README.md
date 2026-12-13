# ubuntu-safe-upgrade

Upgrade guard rails for Ubuntu desktops, especially ones with an NVIDIA card. Three small bash tools:

- **`preflight`** checks the system before a reboot or upgrade. It looks for a single NVIDIA driver branch, kernel modules for the running kernel, the apt pin, a recent snapshot, disk space and GPU temperature. It exits `1` if something would leave you with a broken boot.
- **`safe-upgrade`** replaces `sudo apt upgrade`. It runs preflight, shows a dry run with kernel and driver packages highlighted, asks before going further, takes a timeshift snapshot, upgrades, then runs preflight again.
- **`health-watch`** runs preflight once a day from a systemd timer. If a setting that was fine has quietly changed, it sends you a desktop notification.

Every check can be switched on or off in `/etc/safe-upgrade.conf`.

![preflight output for the 2026-05-04 machine](docs/preflight.svg)

<sub>This is a reconstruction of what preflight would have reported before the reboot described below. The kernel versions are illustrative.</sub>

## Problems it prevents

- No WiFi after a kernel update (`iwlwifi` missing because `linux-modules-extra` was not installed)
- NVIDIA driver broken or black screen after an upgrade (two `nvidia-driver-NNN` branches installed, or `linux-modules-nvidia` missing for the new kernel)
- No older kernel left to boot (`apt autoremove` removed the last good one)
- Unattended upgrades switched back on by a package install
- Upgrading with no snapshot to roll back to

AI agents: see [AGENTS.md](AGENTS.md).

## Why: the 2026-05-04 crash

This was an Ubuntu desktop with an NVIDIA RTX card and an Intel WiFi card. A routine kernel upgrade ran. The next reboot came up with **no WiFi**, so there was no network to fix it with.

Two causes lined up:

1. **`linux-modules-extra-<new kernel>` was not installed.** Newer Ubuntu kernels split drivers across packages. `iwlwifi` lives in the extra modules, so the new kernel booted without a WiFi driver.
2. **Two NVIDIA driver branches, 550 and 580, were installed side by side.** Each pulls its own prebuilt `linux-modules-nvidia-*` package, and the upgrade resolved them inconsistently.

`apt` reported success both times. Nothing warned before the reboot.

The audit the next day found the second problem these tools exist for: **drift**. Automatic upgrades had been switched off, but `unattended-upgrades` had come back as a dependency of another package and `apt-daily-upgrade.timer` was enabled again. Disabling something once does not keep it disabled.

The fixes became checks:

| What went wrong | Check that would have caught it |
|---|---|
| WiFi driver missing for the kernel | `CHECK_KERNEL_MODULES`: the module file exists (`modinfo -k`), not only the package |
| Two NVIDIA branches installed | `CHECK_NVIDIA_SINGLE_BRANCH`, and an apt pin (`CHECK_NVIDIA_PIN`) that keeps a second branch out |
| No known-good kernel to fall back to | `CHECK_HELD_PACKAGES`: hold the last good kernel so `autoremove` can't drop it |
| No rollback point | `CHECK_SNAPSHOT`, plus `safe-upgrade` refusing to run without a fresh timeshift snapshot |
| Upgrades running unattended | `CHECK_NO_AUTO_UPGRADES`, re-checked every day by `health-watch` |

## Install

```bash
git clone https://github.com/axisagents/ubuntu-safe-upgrade
cd ubuntu-safe-upgrade
sudo ./install.sh --timer            # --timer enables the daily health-watch
sudoedit /etc/safe-upgrade.conf      # switch checks on or off
preflight
```

`install.sh` copies the scripts to `/usr/local/bin` and the systemd units to `/etc/systemd/system`. It **overwrites** existing files with the same names in those places. It never overwrites an existing `/etc/safe-upgrade.conf`.

With `--autosnap`, it also installs an apt hook that takes a timeshift snapshot before any apt run that touches kernel, NVIDIA, libc or grub packages.

Requirements:
- bash, apt, and systemd
- timeshift, recommended; without it the snapshot check fails until you set `CHECK_SNAPSHOT=0`
- `nvidia-smi`, only if you have an NVIDIA card

Uninstall with `sudo ./uninstall.sh`. It keeps your config and logs.

## Use

```bash
preflight && sudo reboot      # never reboot on a failed preflight
safe-upgrade                  # instead of sudo apt upgrade
cat /var/lib/health-watch/status
```

Exit codes for `preflight`:
- `0`: OK, possibly with warnings
- `1`: at least one blocker
- `2`: the config file is unsafe

## Configuration

`/etc/safe-upgrade.conf` is sourced as bash, so when the tools run as root, preflight refuses a config file that is not owned by root or that others can write to. Use `SAFE_UPGRADE_CONF=/path` to test another file.

| Setting | Default | What it does |
|---|---|---|
| `CHECK_NVIDIA_SINGLE_BRANCH` | 1 | Fail if two `nvidia-driver-NNN` branches are installed |
| `CHECK_NVIDIA_KMOD` | 1 | Fail if `linux-modules-nvidia-*` for the running kernel is missing |
| `CHECK_NVIDIA_PIN` / `NVIDIA_PIN_FILE` | 1 | Fail if the apt pin file is missing. See `examples/nvidia-pin.example` |
| `CHECK_GPU` / `GPU_TEMP_WARN` | 1 / 85 | Fail if `nvidia-smi` errors; warn above this °C |
| `CHECK_KERNEL_MODULES` | 1 | Extra and WiFi modules exist for the running kernel |
| `CHECK_BOOT_IMAGE` | 1 | `/boot/vmlinuz-$(uname -r)` exists |
| `CHECK_PENDING_KERNEL` | 1 | Warn when kernel packages are waiting in the upgrade |
| `CHECK_HELD_PACKAGES` / `HELD_PACKAGES` | 1 / empty | Warn if a listed package is not on `apt-mark hold` |
| `CHECK_SNAPSHOT` / `SNAPSHOT_MAX_AGE_DAYS` | 1 / 7 | A recent timeshift snapshot exists |
| `SNAPSHOT_REQUIRED` | 1 | `safe-upgrade` stops if the snapshot fails. Override once with `SKIP_SNAPSHOT=1` |
| `CHECK_NO_AUTO_UPGRADES` / `AUTO_UPGRADE_LOCK_FILE` | 1 | `apt-daily-upgrade.timer` disabled and `Unattended-Upgrade "0"` |
| `CHECK_NETWORK` | 1 | At least one connection is up |
| `CHECK_DISK` / `DISK_WARN_GB` / `DISK_FAIL_GB` | 1 / 10 / 4 | Free space on `/` |
| `CHECK_FIREWALL` | 0 | Warn if ufw is inactive |
| `CHECK_CPU_GOVERNOR` / `CPU_GOVERNOR` | 0 / powersave | Warn if the governor differs |
| `CRITICAL_PACKAGES` | kernel, nvidia, grub, systemd, libc6 | Regex for packages highlighted in the dry run |
| `NOTIFY_DESKTOP` | 1 | health-watch sends `notify-send` to logged-in desktop users |
| `NOTIFY_CMD` | empty | Extra command run when a check fails. The report is passed on stdin |

On machines without an `nvidia-driver-*` package, the NVIDIA checks skip themselves.

## Turning automatic upgrades off

Automatic upgrades skip the dry run, so `CHECK_NO_AUTO_UPGRADES` expects them to be off:

```bash
sudo systemctl disable --now apt-daily-upgrade.timer
sudo cp examples/00disable-unattended /etc/apt/apt.conf.d/
```

The `00` prefix makes this file load first. Run `apt-config dump | grep Unattended` to see the value that actually applies.

## If a reboot already went wrong

1. In GRUB, open **Advanced options** and boot the held fallback kernel.
2. Run `sudo timeshift --restore`, or install the missing package, for example `sudo apt install linux-modules-extra-$(uname -r)`.
3. Run `preflight` until it passes, then reboot.

## Limits

- Tested on Ubuntu 24.04 with an NVIDIA 580 driver. Other apt-based distros should work, but no one has checked.
- These tools are checks. They don't fix anything and they don't replace backups.

## License

MIT
