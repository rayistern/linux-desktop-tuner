#!/bin/bash
# install.sh: install linux-desktop-tuner for the current user (and, with --system, the root parts).
#
#   ./install.sh                 user tools: thermal-log, traffic-director, health-check,
#                                ai-supervisor (+ timers), wifi-unstick
#   ./install.sh --system        also root tools, each only if this hardware supports it:
#                                fan-boost (ThinkPad), battery-charge-limit, power-profile-on-ac
#   options: --no-ai       skip health-check and ai-supervisor (no Claude CLI needed)
#            --no-wifi     skip wifi-unstick
#            --dry-run     print what would be done
# Re-running is safe: it updates the programs and never overwrites your config or rules.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
SYSTEM=0 AI=1 WIFI=1 DRY=0
for a in "$@"; do case $a in
  --system) SYSTEM=1;; --no-ai) AI=0;; --no-wifi) WIFI=0;; --dry-run) DRY=1;;
  -h|--help) sed -n '2,12p' "$0"; exit 0;; *) echo "unknown option $a"; exit 2;; esac; done
run() { if [ $DRY = 1 ]; then echo "+ $*"; else "$@"; fi; }
say() { echo "==> $*"; }

LIB="$HOME/.local/share/desktop-tuner"
BIN="$HOME/.local/bin"
CFG="$HOME/.config/desktop-tuner"
UNITS="$HOME/.config/systemd/user"

say "user tools -> $LIB (commands linked into $BIN)"
run mkdir -p "$LIB/bin" "$BIN" "$CFG" "$UNITS" "$HOME/.local/state/desktop-tuner"
run cp bin/tuner-lib.sh bin/thermal-log bin/traffic-director bin/health-check bin/ai-supervisor bin/wifi-unstick "$LIB/bin/"
tools="thermal-log traffic-director"
[ $AI = 1 ] && tools="$tools health-check ai-supervisor"
[ $WIFI = 1 ] && command -v nmcli >/dev/null && tools="$tools wifi-unstick"
for t in $tools; do run ln -sf "$LIB/bin/$t" "$BIN/$t"; done

[ -e "$CFG/tuner.conf" ] || run cp config/tuner.conf.example "$CFG/tuner.conf"
[ -e "$CFG/traffic-director.rules" ] || run cp config/traffic-director.rules.example "$CFG/traffic-director.rules"
if [ $AI = 1 ] && [ ! -e "$CFG/health-context.txt" ]; then
  [ $DRY = 1 ] || cat > "$CFG/health-context.txt" <<'EOF'
# Write what is normal on this machine and past problems worth re-checking, in plain sentences.
# This is sent to Claude with every daily health check. Examples:
#   The root partition is small and normally 90-95% full; flag only under 5 GB free.
#   Past problem: the power profile got stuck on power-saver while plugged in.
EOF
fi

units="thermal-log.service traffic-director.service"
[ $AI = 1 ] && units="$units health-check.timer ai-supervisor.timer ai-supervisor-daily.timer"
[[ " $tools " == *" wifi-unstick "* ]] && units="$units wifi-unstick.service"
for u in systemd/user/*; do run cp "$u" "$UNITS/"; done
run systemctl --user daemon-reload
for u in $units; do run systemctl --user enable --now "$u"; done
for u in thermal-log traffic-director wifi-unstick; do
  systemctl --user is-active -q "$u" 2>/dev/null && run systemctl --user restart "$u" || true
done

if [ $AI = 1 ] && ! command -v claude >/dev/null && [ ! -x "$HOME/.local/bin/claude" ]; then
  echo "NOTE: the Claude Code CLI (claude) was not found; health-check and ai-supervisor need it."
  echo "      Install it, run 'claude' once to sign in (or 'claude setup-token' for unattended jobs)."
fi

if [ $SYSTEM = 1 ]; then
  say "system tools (sudo)"
  run sudo mkdir -p /etc/desktop-tuner
  run sudo cp "$CFG/tuner.conf" /etc/desktop-tuner/tuner.conf
  if [ -r /proc/acpi/ibm/fan ]; then
    say "ThinkPad fan found: fan-boost"
    grep -qs 'fan_control=1' /etc/modprobe.d/*.conf || {
      run sudo sh -c 'echo "options thinkpad_acpi fan_control=1" > /etc/modprobe.d/desktop-tuner-thinkpad-fan.conf'
      echo "NOTE: fan control takes effect after a reboot (or: sudo modprobe -r thinkpad_acpi && sudo modprobe thinkpad_acpi;"
      echo "      reloading the driver can reset the platform power profile, which power-profile-on-ac then fixes)."
    }
    run sudo install -m 755 sbin/fan-boost /usr/local/sbin/
    run sudo cp systemd/system/fan-boost.service /etc/systemd/system/
    run sudo systemctl daemon-reload; run sudo systemctl enable --now fan-boost.service
  else echo "    no ThinkPad fan interface: skipping fan-boost"; fi
  if ls /sys/class/power_supply/BAT*/charge_control_end_threshold >/dev/null 2>&1; then
    say "battery supports a charge limit: battery-charge-limit"
    run sudo install -m 755 sbin/battery-charge-limit /usr/local/sbin/
    run sudo cp systemd/system/battery-charge-limit.service /etc/systemd/system/
    run sudo systemctl daemon-reload; run sudo systemctl enable battery-charge-limit.service
    run sudo systemctl restart battery-charge-limit.service
  else echo "    no battery charge-limit support: skipping"; fi
  if command -v powerprofilesctl >/dev/null; then
    say "power-profiles-daemon found: power-profile-on-ac"
    run sudo install -m 755 sbin/power-profile-on-ac /usr/local/sbin/
    run sudo cp systemd/system/power-profile-on-ac.service /etc/systemd/system/
    run sudo cp udev/99-desktop-tuner-power-profile.rules /etc/udev/rules.d/
    run sudo systemctl daemon-reload; run sudo systemctl enable power-profile-on-ac.service
    run sudo udevadm control --reload
  else echo "    no powerprofilesctl: skipping"; fi
  run sudo install -m 755 system-sleep/desktop-tuner /usr/lib/systemd/system-sleep/desktop-tuner
fi

say "done. Settings: $CFG/tuner.conf   Rules: $CFG/traffic-director.rules"
say "Logs: journalctl --user -u traffic-director; $HOME/.local/state/desktop-tuner/"
