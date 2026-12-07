# Shared helpers for the bash tools. Sourced, not executed.
TUNER_CONF="${TUNER_CONF:-$HOME/.config/desktop-tuner/tuner.conf}"
TUNER_STATE="${TUNER_STATE:-$HOME/.local/state/desktop-tuner}"
mkdir -p "$TUNER_STATE" 2>/dev/null
# shellcheck disable=SC1090
[ -r "$TUNER_CONF" ] && . "$TUNER_CONF"

claude_bin() {
  if [ -n "$CLAUDE_BIN" ]; then echo "$CLAUDE_BIN"; return; fi
  command -v claude 2>/dev/null || { [ -x "$HOME/.local/bin/claude" ] && echo "$HOME/.local/bin/claude"; }
}

# First battery / AC adapter, whatever the platform calls them.
battery_dir() { for d in /sys/class/power_supply/*; do [ "$(cat "$d/type" 2>/dev/null)" = Battery ] && { echo "$d"; return; }; done; }
ac_online() {
  for d in /sys/class/power_supply/*; do
    [ "$(cat "$d/type" 2>/dev/null)" = Mains ] && { cat "$d/online"; return; }
  done
  echo 1   # desktops: no adapter entry means always on mains
}
