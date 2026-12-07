# Per-app limits (examples)

systemd applies a drop-in directory named after a unit-name *prefix* ending in `-` to every
unit whose name starts with that prefix. Desktop apps usually run in transient scopes such as
`app-flatpak-<app-id>-<pid>.scope` or `app-<name>-<pid>.scope`, so a prefix drop-in caps an
app however it was launched (autostart, menu, desktop icon).

Copy a directory into `~/.config/systemd/user/`, rename it for your app, then
`systemctl --user daemon-reload`. It takes effect the next time the app starts. To apply it
to a running app now:
`systemctl --user set-property --runtime <unit> MemoryHigh=1536M MemoryMax=2G CPUQuota=50%`.

Find an app's unit with `cat /proc/<pid>/cgroup`. A Chromium-based app often runs in more than
one scope (a main process and a zygote/renderer scope), and each gets its own quota.
