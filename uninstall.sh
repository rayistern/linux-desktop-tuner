#!/bin/bash
# uninstall.sh: stop and remove everything install.sh added. Keeps your config and logs unless
# --purge is given. Root parts are removed only with --system.
set -uo pipefail
SYSTEM=0 PURGE=0
for a in "$@"; do case $a in --system) SYSTEM=1;; --purge) PURGE=1;; esac; done
U="$HOME/.config/systemd/user"
for u in thermal-log.service traffic-director.service wifi-unstick.service health-check.timer \
         ai-supervisor.timer ai-supervisor-daily.timer; do
  systemctl --user disable --now "$u" 2>/dev/null
done
for f in thermal-log traffic-director wifi-unstick health-check ai-supervisor ai-supervisor-daily; do
  rm -f "$U/$f.service" "$U/$f.timer"
done
systemctl --user daemon-reload
for t in thermal-log traffic-director health-check ai-supervisor wifi-unstick; do
  [ "$(readlink "$HOME/.local/bin/$t")" = "$HOME/.local/share/desktop-tuner/bin/$t" ] && rm -f "$HOME/.local/bin/$t"
done
rm -rf "$HOME/.local/share/desktop-tuner"
[ $PURGE = 1 ] && rm -rf "$HOME/.config/desktop-tuner" "$HOME/.local/state/desktop-tuner"
if [ $SYSTEM = 1 ]; then
  for s in fan-boost battery-charge-limit power-profile-on-ac; do
    sudo systemctl disable --now "$s.service" 2>/dev/null
    sudo rm -f "/etc/systemd/system/$s.service" "/usr/local/sbin/$s"
  done
  sudo rm -f /etc/udev/rules.d/99-desktop-tuner-power-profile.rules /usr/lib/systemd/system-sleep/desktop-tuner \
             /etc/modprobe.d/desktop-tuner-thinkpad-fan.conf
  [ $PURGE = 1 ] && sudo rm -rf /etc/desktop-tuner
  sudo systemctl daemon-reload
  echo "Note: the battery charge limit stays until reboot; the fan returned to firmware auto."
fi
echo "removed."
