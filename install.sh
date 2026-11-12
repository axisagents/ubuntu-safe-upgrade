#!/bin/bash
# install.sh — install safe-upgrade, preflight and health-watch.
# usage: sudo ./install.sh [--timer] [--autosnap]
#   --timer     enable the daily health-watch.timer
#   --autosnap  install the apt hook that snapshots before risky apt runs (needs timeshift)
# An existing /etc/safe-upgrade.conf is never overwritten.
set -eu
[ "$(id -u)" = 0 ] || { echo "run as root: sudo $0 $*"; exit 1; }
cd "$(dirname "$(readlink -f "$0")")"
TIMER=0; AUTOSNAP=0
for a in "$@"; do case "$a" in --timer) TIMER=1;; --autosnap) AUTOSNAP=1;; *) echo "unknown option: $a"; exit 1;; esac; done

install -m 755 bin/preflight bin/safe-upgrade bin/health-watch /usr/local/bin/
if [ -e /etc/safe-upgrade.conf ]; then echo "kept existing /etc/safe-upgrade.conf"
else install -m 644 -o root -g root etc/safe-upgrade.conf /etc/safe-upgrade.conf; echo "installed /etc/safe-upgrade.conf — review it"; fi
install -m 644 systemd/health-watch.service systemd/health-watch.timer /etc/systemd/system/
systemctl daemon-reload
if [ "$TIMER" = 1 ]; then systemctl enable --now health-watch.timer; fi
if [ "$AUTOSNAP" = 1 ]; then
    command -v timeshift >/dev/null || echo "WARNING: timeshift not installed; the hook will log failures until it is"
    install -m 755 bin/apt-autosnap-critical /usr/local/sbin/
    install -m 644 apt/80timeshift-autosnap /etc/apt/apt.conf.d/
fi
echo "done. try: preflight"
