# CLAUDE.md — Master LLM Context File

> This file is automatically read by OpenCode and Claude Code at session start.
> Keep it current. Every correction you make to the LLM should be recorded here
> so the mistake never happens again.

---

## Project Overview

**Name:** trackpad-volume
**What it does:** macOS menubar volume & brightness control via Fn/trackpad gestures. Fn+vertical scroll → volume (media key simulation, posts `.systemDefined` NSEvent to `.cghidEventTap`), Fn+horizontal scroll → brightness (same media-key mechanism, native OSD). Single-file Swift menubar app with CGEventTap.
**Status:** Done — maintenance only

---

## Tech Stack

```
Language:     Swift 5.9+
Framework:    ApplicationServices (CGEventTap), ServiceManagement (login item)
Build:        Swift Package Manager
Deploy:       scripts/deploy.sh → ~/Applications bundle, SMAppService login item
```

---

## Project Structure

```
trackpad-volume/
├── Sources/trackpad-volume/main.swift   # single-file app
├── docs/                                # architecture, decisions, product
├── tasks/                               # current work + backlog
├── scripts/                             # dev utilities
├── AGENTS.md                            # this file (read at session start)
├── CONVENTIONS.md                       # code style rules
├── opencode.json                        # opencode project config
└── Package.swift                        # SPM manifest
```

---

## Code Conventions

- Single-file Swift CLI — keep it that way unless it grows significantly
- `print()` is fine for CLI output (no logger library available/needed)
- Prefer simple functions, no classes unless state requires it
- **Volume** via media key simulation — posts `.systemDefined` NSEvent (subtype 8) to `.cghidEventTap`. No CoreAudio dependency. See `docs/ARCHITECTURE.md` for details.
- **Brightness** via the same media key simulation (`NX_KEYTYPE_BRIGHTNESS_UP/DOWN`, Fn+horizontal swipe) — native OS brightness OSD, no DisplayServices in the app. The DisplayServices/dlopen shared-cache trick survives only in the read-only smoke-check helper (see `docs/SMOKE-CHECK.md`).
- Separate scroll accumulators per mode (`scrollAccumVolume`, `scrollAccumBrightness`), reset on gesture start and when Fn is absent; momentum events consumed iff their parent gesture was
- Build with `swift build -c release`, binary at `.build/release/trackpad-volume`
- Deploy with `scripts/deploy.sh` — builds, signs (`TrackpadVolume Dev`), installs to ~/Applications, registers SMAppService login item. No LaunchAgent (removed — see DECISIONS.md)

---

## What NOT To Do

> These are guardrails. Do not override them without explicit human instruction.

**Code guardrails:**
- **Do not add dependencies** without asking first
- **Do not refactor files** unrelated to the current task
- **Do not remove error handling** to simplify code
- **Do not use `Any` type** — be specific
- **Do not write `TODO` comments** — either implement it or raise it as a task
- **Do not block the event-tap callback** — no synchronous UI, no slow syscalls; the CGEventTap contract requires prompt return (see DECISIONS.md)
- **Do not commit secrets** — use `.env` and ensure `.gitignore` covers it

**Doc references (read these before coding):**
- **`docs/ARCHITECTURE.md`** — Media-key volume simulation, event tap setup, permission flow. Read this first before touching volume control code.
- **`docs/DECISIONS.md`** — Architectural decision log. Check before suggesting alternatives.

**Operating guardrails (from hard-won failures):**
- **Do not set a thinking model as the active model.** Thinking models leave `content` empty and put output in `reasoning_content`, which breaks parsing. The model must be non-thinking local OR frontier.
- **Do not retry the same failing fix more than twice.** Two strikes → escalate to a frontier model, or halt and leave a note.
- **Do not trust your own "it works" — only verified checks confirm success.** This project has no unit tests; ground truth is `docs/SMOKE-CHECK.md` (build + osascript volume readback + the manual checklist). Do not mark a task done on self-judgment.
- **Do not proceed past an unreachable LM Studio or a missing service** — halt and report.
- **Do not invent product or architecture decisions to fill an ambiguous spec** — that is the human's job. Halt and ask.
- **Do not run destructive commands** (`rm -rf`, `git push --force`, drop tables, delete files outside the project) — halt and ask.

---

## Current Focus

**Done.** Volume and brightness both via media key simulation. See `docs/ARCHITECTURE.md` for the full system design. Binary builds with `swift build -c release`.

**Remaining notes:**
- Both controls delegate to macOS media-key subsystems — no device management, no custom HUD, the OS provides the native OSDs
- Steps are on the OS 1/16 grid (6.25%) for both volume and brightness

---

## Verification Gates

- Any commit touching `Sources/trackpad-volume/main.swift` requires
  `docs/SMOKE-CHECK.md` to pass before push
- The pre-commit hook (`scripts/install-hooks.sh`) reminds but does
  not block — the agent is responsible for actually running each check
- Agent self-report of "it works" is not sufficient; every checklist
  item must be individually verified

---

## Key Contacts / Roles

| Role | Name |
|------|------|
| Product owner | (personal project) |
| Lead dev | (personal project) |

---

## LLM Correction Log

> When the LLM makes a mistake and you correct it, log it here.
> This is the most valuable section — it prevents repeat mistakes.
> A project 6 months in should have a rich log. That means the system is working.

| Date | Mistake | Guard Added |
|------|---------|-------------|
| 2026-06-02 | Original code had no proactive Accessibility permission check; user was guessing whether Input Monitoring vs. Accessibility was needed | `.cgSessionEventTap` requires **Accessibility** (AX API) permission, not Input Monitoring. Always call `AXIsProcessTrustedWithOptions` at startup and print clear status. Add `.linkedFramework("ApplicationServices")` to Package.swift for the symbol. |
| 2026-06-04 | Used `Process()` for osascript fallback — user reported lag from fork/exec overhead | Replace with `NSAppleScript` (in-process AppleScript execution). Subprocess spawning adds 50-200ms latency. |
| 2026-06-04 | Tried `kAudioHardwareServiceDeviceProperty_VirtualMasterVolume` symbol directly — not available in Swift scope | Define the FourCharCode manually: `private let kVirtualMasterVolume: AudioObjectPropertySelector = 0x766D7663` ('vmvc'). |
| 2026-06-04 | Virtual master volume read/write works but has slightly more latency than per-channel scalar under fast scroll | This is expected — virtual master goes through system audio processing. Not a bug. Documented in ARCHITECTURE.md. |
| 2026-06-04 | `AGENTS.md` had stale Current Focus still referencing the original `deltaSteps * 12 → 25` change | Keep `Current Focus` in sync with actual project state. Point to docs/ for detailed architecture. |
| 2026-06-04 | Brightness was not implemented | Added DisplayServices-based brightness via `dlopen` from dyld shared cache. Fn+⌥+scroll. `DisplayServicesGetBrightness`/`SetBrightness` on `CGMainDisplayID()`. No IOKit — `AppleLMUController` doesn't exist on Apple Silicon. |
| 2026-06-04 | Used `.maskAlternate` for brightness modifier — must verify no macOS Fn+⌥+scroll conflicts | Option+scroll is used by some system shortcuts, but the Fn requirement disambiguates. Documented in Known Constraints. |
| 2026-06-04 | Used `dlsym(RTLD_DEFAULT, ...)` for DisplayServices symbols — failed on macOS 26 (Tahoe) where framework binary is missing from disk, even though symbols are in dyld shared cache | Use `dlopen("...DisplayServices", RTLD_LAZY)` first, then `dlsym(handle, ...)`. `RTLD_DEFAULT` only searches already-loaded libraries. On Tahoe the framework must be loaded from shared cache. |
| 2026-06-04 | Claimed CoreAudio writes return `noErr` but don't change system volume on Tahoe — WRONG. Verified: CoreAudio `'vmvc'` and element-main writes DO change system volume (osascript readback confirms). Moved NSAppleScript off event-tap thread to fix tap-timeout risk. | CoreAudio scalar writes work on Tahoe. Do not assume breakage without testing write + osascript readback. Always move fallback work off the event-tap thread with `DispatchQueue.global().async` to prevent tap timeout. |
| 2026-06-04 | Changed volume step size from 2% to 16% per step, pxPerStep from 12 to 48 for volume, pxPerStep 11 for brightness (~9% faster), volume step cap from ±5 to ±1, brightness step cap stays ±5 | These are all user-requested tuning values. Document in ARCHITECTURE.md config table. Keep correction log entries for future tuning but don't revert without user request. |
| 2026-06-04 | Switched from CoreAudio to pure NSAppleScript and back twice during debugging | Verified: CoreAudio is correct primary path. NSAppleScript is async fallback. Pure NSAppleScript gave no benefit (same quantization) and lost device listener and float precision. |
| 2026-06-04 | `unsafeBitCast(dlsym(...), to: FunctionType?.self)` — UB when `dlsym` returns nil. Bit-casting a raw null pointer into an Optional C function pointer doesn't reliably produce a `nil` you can guard against. | Guard `dlsym` return with `guard let`, then `unsafeBitCast` to the **non-optional** function type. And verify the code compiles before closing. |
| 2026-06-04 | Volume write could silently no-op on devices with readable but non-settable scalar properties — only read failure triggered AppleScript fallback. | Add `AudioObjectIsPropertySettable` check after successful read. If readable but not settable, fall through to AppleScript. |
| 2026-06-04 | Duplicated AppleScript fallback code in read-failure and settability-failure paths. | Extract into `fallbackAppleScriptVolume(deltaSteps:)` helper with comment noting 0–100 vs 0–1 scale. |
| 2026-06-04 | A capability was declared impossible after failed attempts; it was possible via a different loading strategy. | Before declaring an API or capability "impossible" or "locked down," state the specific test that would prove it impossible and show the output. The claim must be falsifiable, not a summary. |
| 2026-06-04 | A framework was declared broken (writes silently no-op) based on incomplete hardware variation, not on framework failure. | When a system API returns success but has no observable effect, do not declare the framework broken. Isolate the variable (readback, different device, different API tier) before concluding. The failure mode was a read-only property, not a broken write path. |
| 2026-06-04 | Code was elided as `...` in summaries, hiding logic that tripped privacy prompts on first run. | Every line of a diff or code block must be visible in the summary. Elision hides review surfaces. If the code is too long, split the message or paste the critical section in full. |
| 2026-06-04 | Task was declared "done" based on self-assessment; the actual artifact didn't match. | Do not close a task on self-assessment. Ground truth is: a test passed, a file readback matches the requirement, a fresh clone builds. The agent's own "it works" statement is not evidence. Cite the specific verification that proves completion. |
| 2026-07-17 | CLAUDE.md and ARCHITECTURE.md were rewritten (2026-06-27, uncommitted) to describe a media-key volume implementation — including a correction-log row claiming it was done — while `main.swift` at HEAD still used the CoreAudio three-tier fallback. The docs described a plan as a completed fact. | Docs follow verified code, never precede it. Before writing "X was replaced/removed," confirm the code change exists in the working tree and cite the verification (build + smoke evidence). A correction-log row claiming completion is itself a completion claim and needs the same proof. |
| 2026-07-17 | The draft media-key snippet used key state `0x00`/`0x01` in `data1` — the OS silently ignores events with that encoding (no error, no volume change). Correct NX encoding is `0x0A00` (down) / `0x0B00` (up), mirrored into `modifierFlags`. | Verify media-key posting by osascript volume readback, not by absence of errors. Also: the *posting process* must hold the Accessibility grant — a test binary run from an untrusted shell posts silently-dropped events; run the deployed app via `open -n --args --post-volume-key` instead. |
| 2026-07-17 | Three-tier CoreAudio fallback replaced with media key simulation for real: posts `.systemDefined` NSEvent (subtype 8) to `.cghidEventTap`. Removed `CoreAudio` import, `cachedDeviceID`, `deviceListenerCallback`, `VolumeHUDView`, and all fallback paths. `pxPerStepVolume` retuned 48 → 16 (OS step is 6.25% vs old 20%). | Verified 2026-07-17: osascript readback 20 → 19 → 25 (OS 1/16-grid snap), single instance confirmed via pgrep. |
| 2026-07-17 | Brightness had no on-screen feedback — DisplayServices `SetBrightness` changes the value silently, unlike the volume path which got the native OSD from media keys. | Brightness switched to `NX_KEYTYPE_BRIGHTNESS_UP` (2) / `NX_KEYTYPE_BRIGHTNESS_DOWN` (3) through the same `postMediaKey` path; DisplayServices removed from the app (kept read-only in the smoke-check readback script). `pxPerStepBrightness` 11 → 16, step cap ±5 → ±1 (OS step is 6.25% vs old 2%). Verified by DisplayServices readback: 0.8600 → 0.8125 → 0.8750, 1/16-grid snap. |
