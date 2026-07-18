# SMOKE-CHECK.md — Pre-Commit Verification Checklist

**When to run:** before every commit that touches `Sources/trackpad-volume/main.swift`.

## Automated (agent-runnable)

- [ ] **Build** — `swift build -c release` succeeds
- [ ] **Media-key path** — deploy, then:
  ```bash
  osascript -e 'output volume of (get volume settings)'   # note value
  open -n ~/Applications/trackpad-volume.app --args --post-volume-key down
  osascript -e 'output volume of (get volume settings)'   # must be lower (1/16-grid snap)
  open -n ~/Applications/trackpad-volume.app --args --post-volume-key up
  ```
  Restore the original volume afterwards. Note: `open -n` is required — a direct
  binary exec inherits the shell's TCC context and events are silently dropped.
- [ ] **Single instance** — `pgrep -fl trackpad-volume` shows exactly one PID after deploy; launching the app again does not add a second

## Manual (human, physical trackpad)

- [ ] **Volume** — Fn + vertical scroll changes volume (up and down, audible); native macOS volume OSD appears
- [ ] **Brightness** — Fn + horizontal swipe changes brightness (left and right, visible)
- [ ] **Momentum no-leak** — Fn+scroll with a flick, release Fn mid-inertia: the page under the cursor must NOT scroll
- [ ] **Tap resilience** — after ~60s idle, Fn+scroll still works
- [ ] **Permission flow** — launch without Accessibility granted: app stays alive, no popups, menu shows "⚠️ Grant Accessibility Access…"; granting in System Settings activates Fn+scroll within ~2s without relaunch
