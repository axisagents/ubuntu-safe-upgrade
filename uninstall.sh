#!/bin/bash
# uninstall.sh — remove everything install.sh added. Keeps /etc/safe-upgrade.conf and logs.
set -u
[ "$(id -u)" = 0 ] || { echo "run as root: sudo $0"; exit 1; }
systemctl disable --now health-watch.timer 2>/dev/null
rm -f /usr/local/bin/preflight /usr/local/bin/safe-upgrade /usr/local/bin/health-watch \
      /usr/local/sbin/apt-autosnap-critical /etc/apt/apt.conf.d/80timeshift-autosnap \
      /etc/systemd/system/health-watch.service /etc/systemd/system/health-watch.timer
systemctl daemon-reload
echo "removed. kept: /etc/safe-upgrade.conf, /var/log/health-watch.log, /var/log/apt-autosnap.log"
