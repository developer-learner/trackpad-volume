# Architecture — System Design

> Living document. Update when structure changes.
> LLMs read this to understand how the system fits together.

---

## System Overview

Single-file Swift menubar app (`main.swift`) that installs a CGEventTap to intercept scroll-wheel events. Fn+vertical scroll controls volume by synthesizing media key press/release events (`.systemDefined` NSEvent, subtype 8) posted to `.cghidEventTap`, bypassing CoreAudio entirely. Fn+horizontal scroll controls display brightness via DisplayServices (dlopen'd from dyld shared cache). Launch at Login via SMAppService; a single-instance guard prevents duplicate taps.

---

## Key Flows

### Scroll → Volume / Brightness

1. CGEventTap receives scroll-wheel event
2. Momentum-phase events (post-flick inertia, no Fn flag) are consumed iff the gesture that spawned them was consumed — a flick never leaks into the page
3. Callback checks `flags` for Fn (`.maskSecondaryFn`) — if absent, both accumulators reset and the event passes through unchanged
4. On gesture start (`scrollPhase == began`), both accumulators reset — no residue from earlier gestures
5. Horizontal vs vertical: `abs(axis2)` vs `abs(axis1)` — whichever dominates routes to its mode (brightness or volume respectively)
6. Each mode has its own scroll accumulator (`scrollAccumVolume`, `scrollAccumBrightness`); `Int(accumulator / pxPerStep)` clamped to [-1, 1] for volume, [-5, 5] for brightness
7. Mode-specific function called (`changeVolume` / `changeBrightness`) with signed step count, accumulator decremented by `steps * pxPerStep`
8. Event consumed (return nil) → scroll is suppressed, page does not move

### Volume Change — Media Key Simulation

`changeVolume(deltaSteps:)` synthesizes macOS media key events. Each step posts a press + release of `NX_KEYTYPE_SOUND_UP` (0) or `NX_KEYTYPE_SOUND_DOWN` (1) via `NSEvent.otherEvent` with subtype 8, posted to `.cghidEventTap`. This delegates all volume logic (device selection, mixing, HUD) to the OS.

```swift
private func postMediaKey(_ keyType: Int32, down: Bool) {
    // NX system-defined event: data1 high word = key type,
    // low word = key state (0x0A00 down, 0x0B00 up).
    let keyState = down ? 0xA : 0xB
    let data1 = Int((Int(keyType) << 16) | (keyState << 8))
    let event = NSEvent.otherEvent(
        with: .systemDefined, location: .zero,
        modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(keyState << 8)),
        timestamp: 0, windowNumber: 0, context: nil,
        subtype: 8, data1: data1, data2: -1
    )
    event?.cgEvent?.post(tap: .cghidEventTap)
}
```

> **Encoding note:** the key state is `0x0A00` (down) / `0x0B00` (up) in `data1`'s low
> word, mirrored into `modifierFlags`. An earlier draft of this doc claimed `0x00`/`0x01`
> — that encoding posts events the OS ignores. Verified 2026-07-17 by osascript volume
> readback (20 → 19 → 25, matching the OS's 1/16 quantization grid).

Volume moves in the OS-fixed step of 1/16 (6.25%) per key press. Steps are clamped to [-1, 1] per scroll event; `pxPerStepVolume = 16.0` was retuned from 48.0 to keep swipe-distance-per-percent close to the old CoreAudio tuning (20% per 48 px ≈ 6.25% per 16 px).

**Advantages over CoreAudio:**
- Zero device management — OS handles all output devices, headphones, aggregate devices
- Built-in system volume OSD appears automatically (correct icon, position, mute state)
- No CoreAudio framework dependency, no property listeners, no fallback paths
- TCC requirement unchanged: posting events is covered by the same Accessibility grant the event tap already needs

**Why this replaced CoreAudio:** the three-tier fallback (per-channel scalar → main element → virtual master `'vmvc'` → NSAppleScript) was complex, device-dependent, and required maintaining `cachedDeviceID` with a property listener, plus a custom HUD window. Media key simulation deletes all of it and delegates to macOS's own volume subsystem.

---

## Brightness Control

Display brightness is controlled through `DisplayServicesGetBrightness`/`DisplayServicesSetBrightness` loaded at runtime via `dlopen` from the dyld shared cache. `delta = Float(deltaSteps) * 0.02` (2% per step, ±5 steps max per event).

### Loading Approach

```swift
guard let handle = dlopen(
    "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
    RTLD_LAZY
) else { return (nil, nil) }
let get = dlsym(handle, "DisplayServicesGetBrightness")
let set = dlsym(handle, "DisplayServicesSetBrightness")
```

On macOS 26+ (Tahoe), `DisplayServices.framework` binary is **missing from disk** — the symlink `Versions/Current/DisplayServices` points to a non-existent binary. However, the symbols are available through the dyld shared cache, and `dlopen` succeeds. `RTLD_DEFAULT` (used by `dlsym` without `dlopen`) would fail because the framework isn't pre-loaded.

### Why not IOKit

`AppleLMUController` service does not exist on Apple Silicon Macs. `IODisplayConnect` also absent. `AppleARMBacklight` in IORegistry has no user-client for programmatic writes — IORegistry writes are ignored. The `brightness` CLI (nriley) returns `kIOReturnUnsupported` on this hardware.

### Target Display

Controls the main display (`CGMainDisplayID()`, always returns 1 on single-display MacBooks). Does not enumerate or select external displays. `pxPerStepBrightness = 11.0`. Activated by Fn+horizontal two-finger swipe (axis2 dominates axis1).

---

## Event Tap

### Setup

```
tap:      .cgSessionEventTap
place:    .headInsertEventTap
mask:     scrollWheel only
```

`.cgSessionEventTap` requires **Accessibility** permission (AX API), not Input Monitoring.

### Permission Flow

At launch the app checks `AXIsProcessTrustedWithOptions` **without prompting** (deliberate — see DECISIONS.md). If not granted:

- The menu shows "⚠️ Grant Accessibility Access…", deep-linking to the Accessibility pane in System Settings
- A 2-second timer polls `AXIsProcessTrusted`; the moment access is granted, the event tap starts — **no relaunch needed** — and the menu item hides

### Tap-Enable on Timeout

On `.tapDisabledByTimeout` or `.tapDisabledByUserInput`, the callback re-enables the tap. This handles macOS's automatic tap-disable after certain events (fast scroll spam, etc.).

---

## Single Instance & Launch at Login

- **Single-instance guard:** at startup (before the app runs), `NSRunningApplication.runningApplications(withBundleIdentifier:)` is checked; if another instance exists, this one exits. Skipped for bare `swift run` binaries (no bundle ID).
- **Launch at Login:** SMAppService (`SMAppService.mainApp`), toggled from the menu. `deploy.sh` registers it via the `--register-login-item` CLI flag. The legacy LaunchAgent mechanism was removed — two auto-start mechanisms meant duplicate instances (see DECISIONS.md).

### CLI Flags

| Flag | Purpose |
|------|---------|
| `--register-login-item` | Register SMAppService login item and exit (used by deploy.sh) |
| `--post-volume-key up\|down` | Post one media key press/release and exit — automated smoke-test hook (run via `open -n --args` so TCC evaluates the app's own grant) |

---

## Configuration

| Constant | Value | Purpose |
|----------|-------|---------|
| `pxPerStepVolume` | 16.0 | Scroll pixels per volume step (one 6.25% media-key step each) |
| `pxPerStepBrightness` | 11.0 | Scroll pixels per brightness step |
| `brightnessStepScale` | 0.02 | Float delta per brightness step (2% of full scale) |
| `NX_KEYTYPE_SOUND_UP` | 0 | Media key constant for volume up |
| `NX_KEYTYPE_SOUND_DOWN` | 1 | Media key constant for volume down |

---

## Build & Deploy

### Build
```bash
swift build -c release
```
Binary at `.build/release/trackpad-volume`. No Xcode project needed — pure SPM.

### Deploy
```bash
scripts/deploy.sh
```
Builds, signs with the persistent `TrackpadVolume Dev` identity (preserves the TCC grant across rebuilds), installs to `~/Applications/trackpad-volume.app`, registers Launch at Login via SMAppService, and launches. Also migrates old installs: boots out and deletes the legacy `com.user.trackpad-volume` LaunchAgent if present.

---

## Event Flow Diagram

```
CGEvent (scroll wheel)
  │
  ├─ momentum phase? ── Yes ──► consume iff parent gesture was consumed
  │
  ├─ Fn held? ── No ──► reset accumulators, pass through (return event)
  │
  Yes
  │
  ├─ phase == began? ── Yes ──► reset accumulators
  │
  ▼
scrollAccum += delta
  │
  ▼
steps = Int(scrollAccum / pxPerStep), clamped [-1, 1] volume; [-5, 5] brightness
  │
  ├─ steps == 0? ── Yes ──► wait for next event
  │
  No
  │
  ▼
changeVolume → media key press+release to .cghidEventTap   (or changeBrightness → DisplayServices)
  │
  ▼
scrollAccum -= steps * pxPerStep
  │
  ▼
return nil (event consumed)
```

---

## Volume OSD

macOS displays its own system volume OSD automatically when media key events are posted. No custom HUD — the OS handles icon, animation, positioning, and mute state natively.

---

## Known Constraints

- **Fn modifier is hardcoded** to `.maskSecondaryFn`. Cannot be remapped at runtime without recompiling.
- **No input monitoring permission needed** — `.cgSessionEventTap` uses Accessibility API only. The same grant covers posting the synthesized media key events.
- **Accessibility permission:** verified on macOS 26 (Tahoe). The input-monitoring boundary is the surface Apple moves most — re-check on every major OS bump.
- **Volume granularity is OS-fixed** at 1/16 (6.25%) per media-key step. Finer control would require Shift+key semantics (1/64 steps) — not implemented.
- **Brightness uses DisplayServices via dyld shared cache.** Framework binary may be missing on macOS 26+ (Tahoe) but `dlopen` succeeds. Silently no-ops if `dlopen` or `dlsym` fails (e.g., future macOS version removes the symbols from shared cache).
- **Modal conflicts:** Fn+horizontal two-finger swipe has no system-wide binding on macOS. Diagonal scrolls are dominated by whichever axis has larger magnitude; an exact tie is consumed but does nothing.
