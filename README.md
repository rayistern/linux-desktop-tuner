# linux-desktop-tuner

Small, auditable tools that keep a Linux desktop or laptop responsive, plus a Claude Code skill
that captures how to diagnose one that isn't.

It came out of a real debugging session. A docked laptop with the lid closed lagged even while
typing. Every obvious suspect (browser memory, swap, a chat app) was real but secondary. The
main cause was heat: the firmware's fan curve was too gentle, so the CPU kept being clamped to
400 MHz for half-minute stretches. These tools measure that kind of problem, fix what can be
fixed in software, and keep watching.

## What's inside

| Tool | Runs as | What it does |
|------|---------|--------------|
| `thermal-log` | user service | One CSV line a minute: temperature, seconds the CPU was clamped, fan, AC, battery. The yardstick for every change. |
| `traffic-director` | user service | Rules-based (no AI) CPU priority: background apps (chat, sync, updaters) get a low systemd `CPUWeight`, so the apps you use win under contention. Logs the top CPU users every 5 min. |
| `ai-supervisor` | user timers | Claude reviews the traffic-director logs, heat data and memory and fixes what it can itself: it tunes the rules and can restart bloated long-running apps you opt in (none by default) once you step away. It only notifies you about what software can't fix. A live mode checks locally every 5 min and calls the AI only when something is happening; a daily mode reviews the whole day. |
| `health-check` | user timer | A daily Claude verdict (OK / ATTENTION + a few plain-language lines) as a desktop notification. |
| `wifi-unstick` | user service | If Wi-Fi joins an access point but gets no address, switches to another access point of the same network instead of waiting minutes. `--now` gives you a one-click "Fix Wi-Fi" button. |
| `fan-boost` | root service | ThinkPads: full fan speed above a temperature, firmware auto below it. The firmware watchdog reverts the fan to auto if the script stops. |
| `battery-charge-limit` | root oneshot | Charge to 80%, resume below 75% (configurable): less heat and wear on a docked laptop. |
| `power-profile-on-ac` | root + udev | Sets the power-profiles-daemon profile from the charger state, debounced against a flickering dock, and again at boot. |
| `skills/optimize-linux-computer` | Claude Code skill | The diagnostic method: what to check first, how not to be fooled by the numbers, and fixes by effort. |
| `systemd/user-dropins/` | example | Cap a heavy app's memory and CPU however it is launched. |

Everything is plain bash or Python 3 with no dependencies beyond systemd, NetworkManager (for
`wifi-unstick`), `notify-send`, and the [Claude Code](https://docs.claude.com/claude-code) CLI
for the two AI tools.

## Install

```bash
git clone https://github.com/rayistern/linux-desktop-tuner && cd linux-desktop-tuner
./install.sh --dry-run          # see what it would do
./install.sh                    # user tools and timers
./install.sh --system           # also the root tools this hardware supports (sudo)
# options: --no-ai (skip the Claude tools), --no-wifi
```

Then:

- edit `~/.config/desktop-tuner/tuner.conf` (models, thresholds, charge limit, fan temperatures);
- edit `~/.config/desktop-tuner/traffic-director.rules` (which apps yield);
- for the health check, describe what is normal on your machine in
  `~/.config/desktop-tuner/health-context.txt`;
- for the AI tools, sign in once with `claude`, or use `claude setup-token` for unattended jobs.

Re-running `install.sh` updates the programs and never overwrites your config. Run
`./uninstall.sh [--system] [--purge]` to remove everything.

Install the skill for Claude Code:

```bash
mkdir -p ~/.claude/skills && ln -s "$PWD/skills/optimize-linux-computer" ~/.claude/skills/
```

## Where to look

```bash
column -s, -t ~/.local/state/desktop-tuner/thermal.csv | tail    # heat and clamping
journalctl --user -t traffic-director --since -1h                 # top CPU users
cat ~/.local/state/desktop-tuner/ai-supervisor.log                 # what the AI changed and why
ai-supervisor --dry-run    # what it would do right now
ai-supervisor --undo       # revert its last change
tail ~/.local/state/desktop-tuner/health-check.log
```

## Design choices

- **Deterministic first, AI on top.** Moment-to-moment CPU priority is rules-based: fast, free
  and predictable. The AI only edits the rules, and it is slow and rate-limited on purpose.
- **Guardrails in code, not in the prompt.**
  - ai-supervisor can only set weights of 10-100, so it can only make apps yield.
  - Browsers, terminals, the desktop, editors and video-call apps are refused.
  - At most 3 changes per run; every change is commented and logged, and `--undo` reverts it.
  - It may restart only apps you list in `RESTARTABLE_APPS` (empty by default), at most once a day each, and only
    while you are away (screen locked 5 min, or no input for 90 min). Until then the restart
    waits in a queue that is checked every 5 min without calling the AI.
- **A supervisor acts; it doesn't nag.** It fixes problems itself and tells you afterwards.
  It only asks you for things software can't fix, such as a cable, a vent or failing hardware.
- **Model usage is explicit.** Each AI mode uses one configured model. If that model is at its
  usage limit, the mode pauses until the next day rather than silently switching models (an
  optional fallback list exists for the health check).
- **Fail safe.** fan-boost relies on the firmware watchdog, and the fan goes back to firmware auto
  before suspend so it doesn't run all night on battery; traffic-director restores default
  weights when it stops; every root tool is skipped on hardware that does not support it.

See [docs/case-study.md](docs/case-study.md) for the session this came from.

## Compatibility

Developed on Linux Mint 22 (Cinnamon, X11) on a ThinkPad and written to be distribution- and
desktop-agnostic: it needs systemd with cgroup v2 user delegation, which is the default on
current distributions. Hardware-specific parts detect support and skip themselves otherwise.
Contributions for other laptop fan interfaces are welcome.

## License

MIT
