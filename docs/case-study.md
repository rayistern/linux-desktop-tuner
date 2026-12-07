# Case study: "even typing lags"

An anonymized account of the session these tools came from. The numbers are real.

## Machine

- 4-core / 8-thread Intel laptop (11th gen), 32 GB RAM, 8 GB swap file.
- Linux Mint with Cinnamon on X11, about four weeks of uptime.
- Usually docked over USB-C to two external monitors with the lid closed.
- Dual boot: the drive is 1.8 TB, but Linux had a 150 GB partition.

## Symptoms over two weeks

- "Computer crawling", then "even typing into the terminal has latency".
- Gmail sluggish.
- Disk repeatedly near full.
- Wi-Fi sometimes joined but had no internet for minutes after docking.

## What looked guilty (and partly was)

| Suspect | Evidence | Fix | Real impact |
|---|---|---|---|
| Browser open 3+ weeks | 14-25 GB of memory, swap full | Restart with tabs restored; Memory Saver on | Medium |
| WhatsApp in a browser tab **and** in a desktop wrapper | 8.7 GB of site storage on disk; wrapper busy during re-sync | Log out of the tab (cleared the storage); cap the wrapper with systemd | Medium (disk), small (CPU) |
| Snapshots on the root partition | 57 GB, including orphans from disabled schedules (16 GB) | Delete the orphans (with the owner's yes) | Disk only |
| Old app versions, trash | about 5 GB | Removed | Disk only |

## What was actually wrong

An independent review (a second model given the raw task, not the first one's conclusions)
sampled the fastest core once a second and found **every core clamped to 400 MHz in 25-45 s
blocks, 37% of the time.** The package sat at 75-80 C with the laptop 3-4% busy.

- The first pass had dismissed a 400 MHz reading as a blip, because it took one sample.
- The per-app CPU percentages that made the browser look guilty were taken **during** a clamp,
  which inflates them up to 10x.

The owner then mentioned that **under Windows the fan always runs; under Linux it doesn't.**

- The firmware's auto curve held the fan at about 7,500 RPM.
- Forcing full speed (`level disengaged`, about 11,500 RPM) dropped the temperature by about
  15 C.
- Clamping stopped.

## Fixes, one at a time

1. `thermal-log` first, so every change could be measured.
2. `fan-boost`: full speed at 60 C and above, firmware auto at 52 C and below, with the watchdog
   as a safety net. The noise was acceptable to the owner.
3. Battery charge limit 75-80% (the laptop charged non-stop while docked).
4. Power profile left on performance at the owner's request. A lower profile was proposed and
   declined.
5. A regression we caused and caught:
   - Enabling fan control meant reloading `thinkpad_acpi`, which silently reset the platform
     profile to balanced.
   - During a video call the CPU was capped at about 1.2 GHz, with 24% CPU pressure.
   - Restoring performance brought pressure down to 1%.
   - The fix: re-apply the profile at boot and after resume.
6. `traffic-director` with static rules for background apps.
   - A focus-boost mode was dropped after review: the focused window's PID often belongs to a
     helper process, and browsers started through the desktop portal are split across units.
   - CPU weights also cannot reach the desktop shell or X server, which sit outside the user
     manager.
7. `ai-supervisor`: event-triggered live checks plus a daily review, both with guardrails
   enforced in code.
8. `wifi-unstick`.
   - The office access points intermittently stopped handing out addresses (DHCP); the laptop
     waited 45 s per retry on the same dead access point.
   - It now switches to another access point of the same network after 20 s, and never to an
     unrelated saved network: the strongest saved network nearby was a neighbour's.

## Before and after (during a video call)

| | Before | After |
|---|---|---|
| CPU pressure (some, avg10) | 24-44% | 1% |
| Fastest core | 400 MHz in clamps, about 1.2 GHz when capped | 4.2-4.3 GHz |
| Package temperature | 75-80 C idle, 96-98 C peaks | about 67 C average, short peaks in the 80s |
| Clamped minutes | many per hour | 0 in the first hour |
| Disk free | 4 GB | 18 GB (more once orphan snapshots go) |

## Lessons

- Check for clamping before believing any CPU percentage.
- Change one thing at a time, with a logger running.
- Ask the user what the machine does on another OS: "the fan always runs on Windows" was the
  key clue.
- After any hardware or driver tweak, re-verify the settings the user cares about.
- Get a second, independent look before acting on a big conclusion.
