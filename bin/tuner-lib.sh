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

# After a resume, Wi-Fi, the charger and the power profile take a minute to settle. Tools that
# judge the machine's state call this first so they don't report the half-woken state.
RESUME_MARK=/run/desktop-tuner-resumed
settle_after_resume() {
  [ -r "$RESUME_MARK" ] || return 0
  local wait=$(( $(cat "$RESUME_MARK") + ${RESUME_SETTLE_SECS:-120} - $(date +%s) ))
  [ "$wait" -gt 0 ] && sleep "$wait"
  return 0
}
last_resume() { [ -r "$RESUME_MARK" ] && date -d "@$(cat "$RESUME_MARK")" '+%F %T'; }
