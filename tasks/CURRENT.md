# CURRENT.md — Active Task

> Project complete. No active task.

---

## Status

**Menubar app is built, deployed, and verified (2026-07-17).** Fn+scroll volume
via media key simulation (native OS OSD, no CoreAudio), Fn+horizontal brightness
(DisplayServices via `dlopen`). Permission flow is menu-driven with polling (no
relaunch needed after granting). Single-instance guard. Launch at Login via
SMAppService only — legacy LaunchAgent removed, deploy.sh migrates old installs.

Next session: check `tasks/BACKLOG.md` for any remaining polish items.
