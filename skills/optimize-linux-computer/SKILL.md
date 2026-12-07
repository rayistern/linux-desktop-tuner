---
name: optimize-linux-computer
description: Diagnose and fix a slow, laggy, hot, or full Linux desktop or laptop: typing lag, sluggish browser, high load, CPU throttling, fans, swap full, disk full, flaky Wi-Fi, and set up ongoing monitoring (heat log, rules-based CPU priority, Claude-judged health checks and supervisor). Use when the user says their computer is slow, crawling, lagging, hot, loud or quiet fan, out of disk space, out of memory, or asks to tune, optimize or monitor a Linux machine.
---

# Optimize a Linux computer

A field-tested method for finding why a Linux desktop feels slow and fixing the real cause, not the most visible one. Companion tools live in this skill's repository (`linux-desktop-tuner`: `bin/`, `sbin/`, `install.sh`); reference them instead of rewriting them.

## Ground rules

- **Measure before changing; change one thing at a time; re-measure.** Several fixes in one go make it impossible to tell which one worked or which one broke something.
- **Read-only first.** Never kill apps, delete files or snapshots, change power or network settings, or reload drivers without the user's yes. Never kill the terminal the user is running you in.
- **The user's stated preferences win** (for example "no balanced profile", "lid stays closed"). Record them, and check that your changes do not silently undo them.
- **Report your own mistakes plainly** when the data contradicts something you said earlier.
- **Get an independent second look for big conclusions.** Give a fresh subagent the raw task (not your conclusion) and compare. In practice this caught a misdiagnosis that a single pass missed.

## Step 1: is the CPU being clamped? Check this first

Hot laptops (especially thin ones, lid closed on a dock) can force **every core to its minimum frequency (often 400 MHz) for 20-60 s at a time.** Then everything lags, including typing, while memory, disk and "CPU %" all look like the culprit.

- Sample the **fastest** core once a second for 1-3 minutes:
  `for i in $(seq 120); do sort -n /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq | tail -1; sleep 1; done`
  Runs of ~400000 = clamping. **One sample is not evidence either way.** A single `/proc/cpuinfo` read can show 400 MHz in a normal idle moment, or miss a clamp entirely.
- Temperature: `sensors` (Package), and `/sys/class/thermal/thermal_zone*/{type,temp}` (`x86_pkg_temp`).
- Throttle counters: `/sys/devices/system/cpu/cpu*/thermal_throttle/*_throttle_count`; compare deltas over a minute.
- **Interpret CPU % only outside a clamp.** At 400 MHz every process looks up to 10x busier. A browser "using a full core" during a clamp may be using 10% normally.
- Idle at 75-80 C with fans reported at maximum means a cooling problem, not a load problem.

## Step 2: is it CPU, memory, disk I/O or heat?

- Pressure stall info is the best single signal:
  `cat /proc/pressure/{cpu,memory,io}`
  - `some avg60` above ~10% for CPU = programs queue for the CPU.
  - Memory or I/O `full` above ~1% = real stalls.
- Load average vs `nproc`.
- Per-process CPU: use `top -b -n 2 -d 5` (second frame), **not `ps %cpu`**, which is a lifetime average.
- **Memory per app: use cgroup `memory.current`,** not summed RSS. Summed RSS double-counts shared pages: a WhatsApp wrapper "using 3.2 GB" was really 0.9 GB.
  `for f in $(find /sys/fs/cgroup/user.slice -name memory.current); do echo "$(( $(cat $f)/1048576 )) $(basename $(dirname $f))"; done | sort -rn | head`
- Swap: swap that is full but has no `si/so` activity in `vmstat 1` is stale, not a cause. Swap filling over days points to a growing app (usually a browser open for weeks).

## Step 3: power and frequency policy

- `powerprofilesctl get`, `cat /sys/firmware/acpi/platform_profile`, `scaling_max_freq`, `energy_performance_preference`, `intel_pstate/{max_perf_pct,no_turbo}`.
- A machine stuck on power-saver/balanced while on AC caps the CPU around 1-1.3 GHz. Fix: set the profile from the charger state, debounced (`sbin/power-profile-on-ac` + udev rule).
- **Gotcha: reloading `thinkpad_acpi`** (needed to enable fan control) **silently resets the platform profile to balanced.** Re-apply the profile at boot and after any driver reload, and re-check it after every hardware tweak.
- RAPL limits (`/sys/class/powercap/intel-rapl:0/constraint_*_power_limit_uw`) and the charger's wattage (`/sys/class/power_supply/*/`) rule out "underpowered dock".

## Step 4: cooling fixes, in order of effort

1. **Fan curve.**
   - ThinkPad: `cat /proc/acpi/ibm/fan`.
   - Firmware "auto" can run the fan far below its maximum. A user note like "on Windows the fan always runs, on Linux it doesn't" is the clue.
   - Enable `options thinkpad_acpi fan_control=1`, test `echo level disengaged > /proc/acpi/ibm/fan`, and watch temperature for a minute. In one case: auto ~7,500 RPM vs disengaged ~11,500 RPM, and 80 C down to ~65 C.
   - Make it permanent with `sbin/fan-boost`. It refreshes the firmware **watchdog**, so the fan reverts to auto if the script dies.
   - Ask whether the noise is acceptable.
   - `thermald` exits by design on ThinkPads with DYTC (firmware thermal control); it is not an option there.
2. **Battery charge limit** (`charge_control_end_threshold`, e.g. 75-80%) for docked laptops: less heat and less battery wear (`sbin/battery-charge-limit`, re-applied after resume).
3. **Airflow:** lid open, or the laptop stood vertically, as a test. Only if the user is willing.
4. **Hardware:** if idle is still above ~70 C with the lid open and the fan at full, clean the fans and redo the thermal paste. Check firmware updates (`fwupdmgr get-updates`).
5. **Do not** default to a lower power profile if the user said no. A steady clock beats boost-then-clamp, but it is their call.

## Step 5: memory and app hygiene

- **Long-running browsers** (weeks) grow to tens of GB and keep busy renderers. Restart them in a way that keeps tabs (`brave://restart`, `chrome://restart`; Firefox `about:profiles` → Restart normally). Turn on Memory Saver / tab discarding.
- To find the hot tab, use the browser's own task manager (Shift+Esc in Chromium); PIDs do not map to tabs from outside.
- **Web apps duplicated in two places** (for example WhatsApp in a browser tab and in a desktop wrapper) double the cost. Logging out of the web app also clears its IndexedDB store, which can be many GB on disk.
- **Cap chat and background apps with systemd,** not by killing them. Use a prefix drop-in (`~/.config/systemd/user/app-flatpak-<id>-.scope.d/limits.conf` with `MemoryHigh`, `MemoryMax`, `CPUQuota`, `CPUWeight`). It applies however the app is launched, including autostart.
  - Chromium-based apps run in **several scopes** (main plus zygote/renderer), and each gets its own quota; check with `systemctl --user list-units 'app-*'`.
  - Apply it to the running app with `systemctl --user set-property --runtime`.
- **Long AI-assistant terminal sessions** become laggy to type into (the CLI redraws a growing transcript). Suggest a fresh session; nothing persistent depends on it.
- **Desktop shell or X server busy at idle after weeks of uptime:** a reboot is the honest fix.
- Leftover helpers: after closing a flatpak app, check for orphaned processes (`flatpak ps`) and stop the leftover scope.

## Step 6: disk full

- Know the partition layout first: `lsblk -f`. A big drive can give Linux only a small share (for example 150 GB of 1.8 TB, with the rest on a dual-boot Windows partition). That is the structural answer to "why is it always full".
- Biggest consumers: `sudo du -xsh /* | sort -h`, then the home directory: `find ~ -xdev -type f -printf '%s\t%p\n' | sort -rn | head -25`.
- Usual suspects:
  - Snapshot tools on the same partition (Timeshift): orphan snapshots from disabled schedules (hourly/boot) are never pruned. Measure each snapshot's **unique** size by listing it last in one `du` call (du counts hard-linked files once, at their first appearance).
  - Trash, browser site storage (`storage/default/<site>/idb`), old app versions (`~/.local/share/claude/versions`), installers in Downloads, git packs.
- Deleting snapshots or user files always needs an explicit yes. List the items with sizes first.

## Step 7: network flakiness (Wi-Fi joins but no internet)

- `journalctl -u NetworkManager` showing association OK but `dhcp4 ... no lease` and `ip-config-unavailable` after 45 s means the access point is not giving out addresses. It is not the laptop's fault, and it is often only one AP of several.
- Fix: `bin/wifi-unstick` switches to another AP **of the same network or its sister networks on the same radios** (same last three bytes of the BSSID). It never switches to an unrelated saved network, and the strongest saved network may be a neighbour's.
- Ethernet "no carrier" on a dock adapter that is present = cable or wall port.

## Step 8: ongoing monitoring (install the tools)

`./install.sh` (user) and `./install.sh --system` (root parts, auto-detected per hardware):

- **thermal-log:** one CSV line a minute (temperature, clamp seconds, fan, AC, battery). This is the yardstick for every change.
- **traffic-director:** static, rules-based CPU weights for background apps (deterministic, about 0.1-1% CPU).
  - Weights only compete among siblings in the cgroup tree: the desktop shell and X server sit outside the user manager, so they can neither be starved nor out-prioritized.
  - A focus-boost mode was tried and dropped because it boosted the wrong units.
- **health-check:** a daily Claude verdict (OK/ATTENTION) as a notification. Machine-specific knowledge goes in `~/.config/desktop-tuner/health-context.txt`.
  - Robustness lessons: find the verdict line anywhere in the output (the CLI may print warnings first); surface "sign-in ends" warnings; handle usage limits deliberately (skip, or fall back only if the user wants).
- **ai-supervisor:** Claude tunes the traffic-director rules.
  - **Live mode:** a cheap local trigger every 5 min (CPU pressure, clamping, an unruled busy background app). The AI is called at most every 20 min, plus a routine look every 2 h.
  - **Daily mode:** reviews the whole day.
  - **Guardrails are enforced in code, not in the prompt:** weights 10-100 only, protected interactive apps refused, at most 3 changes per run, every change commented and logged, `--undo`.
  - Each model call counts against the user's plan usage limits, which their interactive sessions share; agree with the user which model each mode uses.

## Reporting to the user

- Lead with what is wrong now and the one thing most likely to fix it, with the number that shows it.
- Name what you ruled out and why, briefly.
- Separate "done" from "needs your yes" from "optional later".
- After changes, give a before/after table from real measurements, not expectations.
- Keep a written plan (problems with evidence, what is in place, phased next steps, success criteria, decisions needed) when the work spans more than one session.

## Pitfalls seen in practice

- Calling a single 400 MHz sample "a blip". Sample over minutes.
- Ranking apps by CPU % sampled during a clamp.
- Summing RSS across processes.
- Enabling fan control by reloading the driver, which reset the power profile; nobody noticed until the user's video call lagged.
- Installing packages without the user asking; the permission layer may block it. A small script with a safety watchdog can do the job instead.
- Launch wrappers and desktop-file overrides with odd flags (for example `--ozone-platform-hint=auto` for touchpad pinch-zoom) are usually deliberate. Search past notes or transcripts before calling them accidental.
- An app launched by clicking a link inside another app inherits that app's cgroup (it shows up under `xdg-desktop-portal.service` or the other app's scope). This is harmless, but it confuses per-app accounting until the app is restarted from its own launcher.
