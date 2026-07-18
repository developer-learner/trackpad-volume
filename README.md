# trackpad-volume

macOS menu-bar volume & brightness control via trackpad gestures.
Fn+vertical scroll → volume. Fn+horizontal swipe → brightness.

## For end users (download)

1. Download `trackpad-volume.app` (ask the developer for the zip)
2. Drag to `~/Applications`
3. **Right-click → Open** the first time (self-signed, Gatekeeper bypass)
4. Click the menubar icon → **⚠️ Grant Accessibility Access…** — this opens
   System Settings; enable trackpad-volume there. The app activates within a
   couple of seconds, no relaunch needed.
5. Use the menubar icon to toggle **Launch at Login**

## For developers (build from source)

### One-time setup: code signing identity

Before first `scripts/deploy.sh`, create a self-signed code signing certificate:

1. Open **Keychain Access → Certificate Assistant → Create a Certificate**
2. Set **Name:** `TrackpadVolume Dev`, **Identity Type:** `Self Signed Root`, **Certificate Type:** `Code Signing`
3. Click **Create**

This preserves your Accessibility permission grant across rebuilds.

```bash
git clone https://github.com/developer-learner/trackpad-volume.git
cd trackpad-volume
scripts/deploy.sh
```

The script builds, signs, installs `~/Applications/trackpad-volume.app`,
registers Launch at Login (SMAppService), and launches the app. Then grant
Accessibility via the menubar item as above.

## How it works

A Swift menubar app with a CGEventTap intercepting scroll-wheel events when Fn (🌐) is held:

| Gesture | Action |
|---------|--------|
| Fn + vertical scroll | Volume |
| Fn + horizontal swipe | Brightness |
| Regular scroll (no Fn) | Normal page scrolling |

**Volume:** synthesized media key events (`NX_KEYTYPE_SOUND_UP/DOWN` posted to
the HID event tap). The OS handles device selection, mixing, mute, and shows
its native volume OSD — no CoreAudio, no custom HUD.

**Brightness:** `DisplayServicesGetBrightness`/`SetBrightness` loaded at runtime
via `dlopen` from the dyld shared cache. Works on Apple Silicon (macOS 26+).

## Requirements

macOS 13+, Swift 5.9+ (to build). No Xcode needed.

## Architecture

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
