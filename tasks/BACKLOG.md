# BACKLOG.md — Task Queue

> Ordered by priority. Top = next up.

---

## Up Next

(None — project is feature-complete for personal use.)

---

## Later

(None.)

---

## Icebox (someday/maybe)

- Brightness for the display under the cursor (currently main display only)
- Brightness via media key simulation too (`NX_KEYTYPE_BRIGHTNESS_UP/DOWN`) — would gain the native OSD and drop the DisplayServices dlopen; loses the finer 2% step granularity
- Support for tap-hold instead of Fn modifier (e.g., three-finger scroll)
- Notarized distribution (requires Apple Developer Program + hardened runtime entitlements)

---

## Completed

| Task | Completed | Notes |
|------|-----------|-------|
| Initial CLI prototype | 2026-06-04 | Basic Fn+scroll volume via CoreAudio |
| Three-tier volume fallback | 2026-06-04 | Superseded 2026-07-17 by media keys |
| DisplayServices brightness | 2026-06-04 | Via `dlopen` from dyld shared cache |
| dlsym UB fix | 2026-06-04 | Guard null pointer before `unsafeBitCast` |
| Menubar app | 2026-06-04 | NSStatusItem, Quit, Launch at Login toggle |
| Custom icon | 2026-06-04 | Trackpad + chevron, template-aware |
| Packaging | 2026-06-04 | Info.plist tracked, deploy script |
| Stable code signing identity | 2026-06-27 | `TrackpadVolume Dev` self-signed cert, preserves TCC grant |
| Custom volume HUD | 2026-06-27 | Removed 2026-07-17 — native OS OSD via media keys |
| Media-key volume refactor | 2026-07-17 | Replaces CoreAudio tiers; verified by osascript readback |
| Permission UX | 2026-07-17 | Menu deep-link + AXIsProcessTrusted polling, no relaunch |
| Single instance + SMAppService | 2026-07-17 | LaunchAgent removed; deploy.sh migrates |
| Momentum/accumulator fixes | 2026-07-17 | Flick no longer leaks into page; per-gesture accumulator reset |
| CI for Swift | 2026-07-17 | Replaced dead Python-template workflow with macOS swift build |
| Remove stale template files | 2026-07-17 | BLUEPRINT.md, bootstrap.sh, new-project.sh deleted |
