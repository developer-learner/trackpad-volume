import Cocoa
import ApplicationServices
import ServiceManagement

// MARK: - Configuration

private let pxPerStepVolume: Double = 16.0
private let pxPerStepBrightness: Double = 11.0
private let brightnessStepScale: Float = 0.02
private let debugPrints = false


// MARK: - State

private var scrollAccumVolume: Double = 0
private var scrollAccumBrightness: Double = 0
private var consumeMomentum = false
private var eventTap: CFMachPort?

// MARK: - Volume Control (media key simulation)

private let NX_KEYTYPE_SOUND_UP: Int32 = 0
private let NX_KEYTYPE_SOUND_DOWN: Int32 = 1

private func postMediaKey(_ keyType: Int32, down: Bool) {
    // NX system-defined event: data1 high word = key type,
    // low word = key state (0x0A00 down, 0x0B00 up).
    let keyState = down ? 0xA : 0xB
    let data1 = Int((Int(keyType) << 16) | (keyState << 8))
    let event = NSEvent.otherEvent(
        with: .systemDefined,
        location: .zero,
        modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(keyState << 8)),
        timestamp: 0,
        windowNumber: 0,
        context: nil,
        subtype: 8,
        data1: data1,
        data2: -1
    )
    event?.cgEvent?.post(tap: .cghidEventTap)
}

private func changeVolume(deltaSteps: Int) {
    guard deltaSteps != 0 else { return }
    let keyType = deltaSteps > 0 ? NX_KEYTYPE_SOUND_UP : NX_KEYTYPE_SOUND_DOWN
    for _ in 0..<abs(deltaSteps) {
        postMediaKey(keyType, down: true)
        postMediaKey(keyType, down: false)
    }
}


// MARK: - Brightness Control

private typealias DisplayServicesGetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
private typealias DisplayServicesSetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32

private let displayServices: (get: DisplayServicesGetBrightness?, set: DisplayServicesSetBrightness?) = {
    guard let handle = dlopen(
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
        RTLD_LAZY
    ) else { return (nil, nil) }
    guard let symGet = dlsym(handle, "DisplayServicesGetBrightness"),
          let symSet = dlsym(handle, "DisplayServicesSetBrightness") else {
        return (nil, nil)
    }
    let get = unsafeBitCast(symGet, to: DisplayServicesGetBrightness.self)
    let set = unsafeBitCast(symSet, to: DisplayServicesSetBrightness.self)
    return (get, set)
}()

private func changeBrightness(deltaSteps: Int) {
    guard deltaSteps != 0 else { return }
    guard let get = displayServices.get, let set = displayServices.set else { return }

    var brightness: Float = 0
    guard get(CGMainDisplayID(), &brightness) == 0 else { return }

    brightness = max(0, min(1, brightness + Float(deltaSteps) * brightnessStepScale))
    _ = set(CGMainDisplayID(), brightness)
}


// MARK: - Permission Check

private func checkAccessibility(prompt: Bool) -> Bool {
    let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
    let opts: CFDictionary = [key: prompt] as CFDictionary
    return AXIsProcessTrustedWithOptions(opts)
}

// MARK: - Event Tap Callback

private let kScrollPhaseBegan: Int64 = 1

private let eventCallback: CGEventTapCallBack = { proxy, type, event, refcon in
    switch type {
    case .scrollWheel:
        // Momentum events carry no Fn flag; consume them iff the gesture that
        // spawned them was consumed, so a flick doesn't leak into the page.
        let momentumPhase = event.getIntegerValueField(.scrollWheelEventMomentumPhase)
        if momentumPhase != 0 {
            return consumeMomentum ? nil : Unmanaged.passUnretained(event)
        }

        guard event.flags.contains(.maskSecondaryFn) else {
            consumeMomentum = false
            scrollAccumVolume = 0
            scrollAccumBrightness = 0
            return Unmanaged.passUnretained(event)
        }

        if event.getIntegerValueField(.scrollWheelEventScrollPhase) == kScrollPhaseBegan {
            scrollAccumVolume = 0
            scrollAccumBrightness = 0
        }
        consumeMomentum = true

        let deltaY = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)
        let deltaX = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis2)
        let absY = abs(deltaY)
        let absX = abs(deltaX)

        if absX > absY {
            scrollAccumBrightness -= deltaX
            let steps = max(-5, min(5, Int(scrollAccumBrightness / pxPerStepBrightness)))
            if steps != 0 {
                changeBrightness(deltaSteps: steps)
                if debugPrints {
                    let dir = steps > 0 ? "right" : "left"
                    print("  Fn+horizontal \(dir): brightness (\(abs(steps)) step\(abs(steps) == 1 ? "" : "s"))")
                    fflush(stdout)
                }
                scrollAccumBrightness -= Double(steps) * pxPerStepBrightness
            }
        } else if absY > absX {
            scrollAccumVolume += deltaY
            let steps = max(-1, min(1, Int(scrollAccumVolume / pxPerStepVolume)))
            if steps != 0 {
                changeVolume(deltaSteps: steps)
                if debugPrints {
                    print("  Fn+scroll \(steps > 0 ? "up" : "down"): volume")
                    fflush(stdout)
                }
                scrollAccumVolume -= Double(steps) * pxPerStepVolume
            }
        }

        return nil

    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
        return Unmanaged.passUnretained(event)

    default:
        break
    }
    return Unmanaged.passUnretained(event)
}

// MARK: - Status Bar Icon

private func statusBarIcon() -> NSImage {
    let size = NSSize(width: 18, height: 18)
    let image = NSImage(size: size)
    image.isTemplate = true

    image.lockFocus()

    let rect = NSRect(x: 1.5, y: 1.5, width: 15, height: 15)
    let trackpad = NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3)
    trackpad.lineWidth = 1.5
    NSColor.black.setStroke()
    trackpad.stroke()

    let chevron = NSBezierPath()
    chevron.move(to: NSPoint(x: 5, y: 7))
    chevron.line(to: NSPoint(x: 9, y: 11))
    chevron.line(to: NSPoint(x: 13, y: 7))
    chevron.lineWidth = 1.5
    chevron.lineCapStyle = .round
    chevron.lineJoinStyle = .round
    NSColor.black.setStroke()
    chevron.stroke()

    image.unlockFocus()
    return image
}

// MARK: - App Delegate

class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var launchAtLoginItem: NSMenuItem?
    private var permissionItem: NSMenuItem?
    private var permissionTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenuBar()

        if checkAccessibility(prompt: false) {
            accessibilityGranted()
        } else {
            // Poll so the tap starts as soon as the user grants access,
            // without requiring a relaunch.
            permissionTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
                if checkAccessibility(prompt: false) {
                    self?.accessibilityGranted()
                }
            }
        }
    }

    private func accessibilityGranted() {
        permissionTimer?.invalidate()
        permissionTimer = nil
        permissionItem?.isHidden = true
        setupEventTap()
    }

    @objc private func openAccessibilitySettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSMenuItem) {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
                sender.state = .off
            } else {
                try SMAppService.mainApp.register()
                sender.state = .on
            }
        } catch {
            if debugPrints { print("Launch at Login toggle failed: \(error)") }
        }
    }

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem?.button?.image = statusBarIcon()

        let menu = NSMenu()
        menu.delegate = self

        permissionItem = NSMenuItem(title: "⚠️ Grant Accessibility Access…",
                                    action: #selector(openAccessibilitySettings),
                                    keyEquivalent: "")
        permissionItem?.isHidden = checkAccessibility(prompt: false)
        menu.addItem(permissionItem!)

        launchAtLoginItem = NSMenuItem(title: "Launch at Login",
                                       action: #selector(toggleLaunchAtLogin(_:)),
                                       keyEquivalent: "")
        launchAtLoginItem?.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(launchAtLoginItem!)

        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit",
                                action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: "q"))

        statusItem?.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        launchAtLoginItem?.state = SMAppService.mainApp.status == .enabled ? .on : .off
        permissionItem?.isHidden = eventTap != nil
    }
}

// MARK: - Event Tap Setup

private func setupEventTap() {
    let eventMask = (1 << CGEventType.scrollWheel.rawValue) as CGEventMask

    guard let tap = CGEvent.tapCreate(
        tap: .cgSessionEventTap,
        place: .headInsertEventTap,
        options: .defaultTap,
        eventsOfInterest: eventMask,
        callback: eventCallback,
        userInfo: nil
    ) else {
        if debugPrints { print("Event tap creation failed") }
        return
    }
    eventTap = tap

    let rls = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
    CFRunLoopAddSource(CFRunLoopGetCurrent(), rls, .commonModes)
}

// MARK: - Entry

// Smoke-test hook (see docs/SMOKE-CHECK.md): post one volume key and exit.
// Must run via LaunchServices (`open --args`) so TCC evaluates the app's own grant.
if let flagIndex = CommandLine.arguments.firstIndex(of: "--post-volume-key") {
    let direction = CommandLine.arguments.count > flagIndex + 1 ? CommandLine.arguments[flagIndex + 1] : "down"
    let keyType = direction == "up" ? NX_KEYTYPE_SOUND_UP : NX_KEYTYPE_SOUND_DOWN
    postMediaKey(keyType, down: true)
    postMediaKey(keyType, down: false)
    usleep(300_000)
    exit(0)
}

if CommandLine.arguments.contains("--register-login-item") {
    if SMAppService.mainApp.status == .enabled {
        print("Already registered as a login item.")
        exit(0)
    }
    do {
        try SMAppService.mainApp.register()
        print("Registered as a login item.")
        exit(0)
    } catch {
        print("Login item registration failed: \(error)")
        exit(1)
    }
}

// Single-instance guard (skipped for bare `swift run` binaries with no bundle ID).
if let bundleID = Bundle.main.bundleIdentifier {
    let myPID = ProcessInfo.processInfo.processIdentifier
    let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        .filter { $0.processIdentifier != myPID }
    if !others.isEmpty {
        exit(0)
    }
}

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
