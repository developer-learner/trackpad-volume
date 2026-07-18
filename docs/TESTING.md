# TESTING.md — Testing Strategy

> Strategy and conventions, not results.
> This project has no unit-test suite — event taps, media key posting, and
> DisplayServices are hardware/TCC-bound APIs that cannot be unit tested
> without a real, permission-granted session.

---

## Philosophy

- No unit tests — the logic worth testing is inseparable from hardware/TCC-bound APIs
- CI (`.github/workflows/ci.yml`) verifies the release build compiles on macOS
- Every behavior change is verified via `docs/SMOKE-CHECK.md`: an automated
  media-key check (osascript volume readback) plus a manual gesture checklist
- Ground truth is observed behavior (volume readback, visible brightness), never
  self-assessment

---

## Manual Test Checklist

Run the deployed app and verify each scenario:

### Volume

| Scenario | Steps | Expected |
|----------|-------|----------|
| Any output device | Fn+vertical scroll | Volume changes in 6.25% OS steps; native OSD appears |
| Device switch | Swap headphones/speakers mid-session, Fn+scroll | Volume changes on the new device (OS routes media keys) |
| Mute edge | Scroll down repeatedly | Volume stays at 0, no overflow |
| Max edge | Scroll up repeatedly | Volume stays at max, no overflow |
| No Fn | Scroll without holding Fn | Normal page scrolling, no volume change |
| Momentum | Fn+flick, release Fn mid-inertia | Page does not scroll |

### Brightness

| Scenario | Steps | Expected |
|----------|-------|----------|
| Normal | Fn+horizontal swipe | Brightness changes smoothly |
| External monitor | Connect external display | Brightness adjusts on built-in display (only CGMainDisplayID) |
| Min edge | Swipe left repeatedly | Brightness stays at 0 |
| Max edge | Swipe right repeatedly | Brightness stays at 1 |

### Launch at Login / Instances

| Scenario | Steps | Expected |
|----------|-------|----------|
| SMAppService toggle | Click menu → "Launch at Login" | App appears in System Settings → Login Items |
| Toggle off | Click again | Removed from Login Items |
| Deploy | `scripts/deploy.sh` | App relaunches; legacy LaunchAgent (if any) removed |
| Single instance | Launch the app twice | Second launch exits; one PID in `pgrep -fl trackpad-volume` |

### Accessibility

| Scenario | Steps | Expected |
|----------|-------|----------|
| First launch | Open `.app` without grant | No popup; menu shows "⚠️ Grant Accessibility Access…" |
| Grant | Enable in System Settings | Fn+scroll works within ~2s, no relaunch; menu item hides |
| Rebuild | `scripts/deploy.sh` | Grant survives (persistent `TrackpadVolume Dev` signing identity) |

---

## What We Don't Test

- Media key handling internals (OS volume subsystem — Apple tests those)
- DisplayServices internals (private framework, tested by Apple)
- CGEventTap (system API, tested by Apple)
- NSStatusItem / NSMenu rendering (AppKit, tested by Apple)
