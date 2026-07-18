# DECISIONS.md — Architectural Decision Log

> Every non-obvious technical decision goes here with the reasoning.
> This prevents the LLM from "helpfully" undoing choices you already made.
> Format: date, decision, why, what not to suggest.

---

## Template

```
## YYYY-MM-DD — [Decision title]

**Decision:** [What was decided]
**Alternatives considered:** [What else was evaluated]
**Reason:** [Why this choice was made]
**Do not suggest:** [What the LLM should not propose as a "fix"]
```

---

## Decisions

## 2026-07-17 — Volume via media key simulation (replaces CoreAudio + custom HUD)

**Decision:** `changeVolume` posts synthesized media key events (`.systemDefined` NSEvent, subtype 8, `NX_KEYTYPE_SOUND_UP`/`DOWN`, key state `0x0A00`/`0x0B00`) to `.cghidEventTap`. The three-tier CoreAudio fallback, `cachedDeviceID` + property listener, NSAppleScript fallback, and the custom `VolumeHUD` window are all removed.

**Alternatives considered:** Keeping CoreAudio (three-tier + AppleScript fallback, custom HUD) — worked but carried device management, thread-safety concerns, and a hand-rolled HUD. Pure NSAppleScript — previously tested, no benefit.

**Reason:** Media keys delegate device selection, mixing, mute state, and the OSD to macOS. ~150 lines deleted. Same Accessibility grant covers posting. Verified 2026-07-17 by osascript readback (volume snaps on the OS 1/16 grid). Sensitivity retuned: `pxPerStepVolume` 48 → 16 to compensate for the smaller OS-fixed step (6.25% vs the old 20%).

**Do not suggest:** Reintroducing CoreAudio for "finer control" (Shift+key 1/64 steps would be the path if ever needed), re-adding a custom HUD (2026-06-27 HUD decision below is **superseded** — the OS OSD replaces it), or changing the key-state encoding — `0x00`/`0x01` was a documented-but-wrong draft; the OS silently ignores it.

## 2026-07-17 — SMAppService only; LaunchAgent removed; single-instance guard

**Decision:** Launch at Login uses `SMAppService.mainApp` exclusively (menu toggle + `--register-login-item` flag used by deploy.sh). The LaunchAgent plist is gone; deploy.sh boots out and deletes any legacy agent. A startup guard exits if another instance with the same bundle ID is running.

**Alternatives considered:** LaunchAgent only (previous deploy flow) — auto-restarts on deploy, but coexisted with the SMAppService menu toggle, so enabling both launched two instances at login.

**Reason:** Two auto-start mechanisms + no instance guard = duplicate taps, duplicate menu icons, nondeterministic event consumption. One modern mechanism plus a guard removes the class of bug.

**Do not suggest:** Re-adding a LaunchAgent for auto-restart, or removing the single-instance guard as "dead code".

## 2026-06-27 — No synchronous UI in event-tap callback path

**Decision:** No synchronous UI (alerts, popups, modal dialogs, or anything
that blocks the main thread or the RunLoop) in the CGEventTap callback path
or any code reachable from the scroll-wheel handler.

**Alternatives considered:** Dispatch the HUD overlay to a background queue
or use non-blocking feedback (NSSound.beep, transient NSStatusItem highlight).
These were not adopted at the time — the synchronous approach was simpler.

**Reason:** A synchronous volume-change popup in the event-tap callback
caused a cascade: blocking the callback triggered kCGEventTapDisabledByTimeout,
which combined with KeepAlive+terminate into a crash loop, and masked the
deletion of the `eventTap = tap` reference that the re-enable path depends on.
The CGEventTap contract requires callbacks to return promptly.

**Do not suggest:** Re-adding synchronous UI in the callback path. Any
user-facing feedback must use non-blocking dispatch only.

## 2026-06-27 — [SUPERSEDED 2026-07-17] Volume HUD: NSWindow + NSView draw(:), cursor-follows, no dependency

> Superseded by the media-key decision above — the custom HUD was removed;
> the OS OSD replaces it. Kept for history.

**Decision:** Implement the volume HUD as an `NSWindow` with a custom `NSView` subclass that draws via `draw(_:)`. Positioned top-center of the screen containing the cursor. Fades in over 0.15s, displays for 1.5s, fades out over 0.3s. Debounced via `cancelPreviousPerformRequests` pattern.

**Alternatives considered:** Third-party HUD library, SwiftUI overlay, IOKit backlight overlay, NSPopover, NSAlert. All rejected for either dependency weight, threading complexity, or blocking behavior.

**Reason:** NSWindow + draw(_:) is zero-dependency, sub-millisecond draw, uses only Foundation/AppKit already available. The non-blocking dispatch (`DispatchQueue.main.async` from the CoreAudio write path) keeps the HUD off the event-tap thread entirely, respecting the "no sync UI in callback path" decision above.

**Do not suggest:** Changing to SwiftUI (requires new dependency chain), adding a library (SFSymbols, etc.), moving HUD to a background thread (NSView must be on main), or showing the HUD from within the event-tap callback.

## 2026-06-27 — Persistent self-signed code signing identity

**Decision:** Sign the app bundle with a persistent self-signed identity (`TrackpadVolume Dev`) instead of ad-hoc signing.

**Alternatives considered:** Ad-hoc signing (current), Apple Developer Program signing.

**Reason:** TCC keys Accessibility permission grants to the code signing cdhash. Ad-hoc signing generates a new cdhash on every build, invalidating the grant. A persistent self-signed identity preserves the cdhash across rebuilds.

**Do not suggest:** Falling back to ad-hoc if the identity is missing, or adding Apple Developer Program enrollment. Hard-fail with setup instructions.

## 2026-07-17 — Brightness via media key simulation (native OSD)

**Decision:** Control brightness by posting `NX_KEYTYPE_BRIGHTNESS_UP` (2) / `NX_KEYTYPE_BRIGHTNESS_DOWN` (3) through the same `postMediaKey` path as volume, replacing the dlopen'd `DisplayServicesSet/GetBrightness` calls. Steps clamped to ±1 per scroll event, `pxPerStepBrightness = 16.0`.

**Alternatives considered:** Keep DisplayServices and add a custom brightness HUD (re-introduces the HUD complexity the volume refactor deleted); DisplayServices + trigger the OSD separately (no public API for that).

**Reason:** Gains the native macOS brightness OSD for free, removes the private-framework dlopen from the app, and unifies volume and brightness on one mechanism. Cost: step granularity coarsens from 2% to the OS's 6.25% grid — same trade already accepted for volume. Verified 2026-07-17 by DisplayServices readback (0.8600 → 0.8125 → 0.8750, 1/16-grid snap).

**Do not suggest:** Re-adding DisplayServices set-calls to the app. Read-only DisplayServices use remains fine for verification tooling (SMOKE-CHECK readback script).

---

> Add new decisions above this line, newest first.
