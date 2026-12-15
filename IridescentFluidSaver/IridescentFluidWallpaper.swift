import Cocoa
import MetalKit
import IOKit.ps

final class DesktopWallpaperAppDelegate: NSObject, NSApplicationDelegate {
    private var windows: [NSWindow] = []
    private var mtkViews: [MTKView] = []
    private var renderers: [FluidMetalRenderer] = []
    private var statusItem: NSStatusItem?
    private var batteryTimer: Timer?
    private let audioMonitor = SystemAudioMonitor()

    private let defaults = UserDefaults.standard
    private let keyPaused = "isUserPaused"
    private let keyFPS = "targetFPS"
    private let keyPauseOnBattery = "pauseOnBattery"
    private let keyPalette = "paletteIndex"
    private let keyMusicReactive = "musicReactive"

    private var isUserPaused: Bool {
        get { defaults.bool(forKey: keyPaused) }
        set { defaults.set(newValue, forKey: keyPaused) }
    }

    private var targetFPS: Int {
        get {
            let v = defaults.integer(forKey: keyFPS)
            return v > 0 ? v : 30
        }
        set { defaults.set(newValue, forKey: keyFPS) }
    }

    private var pauseOnBattery: Bool {
        get { defaults.bool(forKey: keyPauseOnBattery) }
        set { defaults.set(newValue, forKey: keyPauseOnBattery) }
    }

    private var paletteIndex: Int {
        get { defaults.integer(forKey: keyPalette) }
        set { defaults.set(newValue, forKey: keyPalette) }
    }

    private var musicReactive: Bool {
        get { defaults.bool(forKey: keyMusicReactive) }
        set { defaults.set(newValue, forKey: keyMusicReactive) }
    }

    private var statusMenuItem: NSMenuItem?
    private var toggleAnimItem: NSMenuItem?
    private var musicReactiveItem: NSMenuItem?
    private var pauseBatteryItem: NSMenuItem?
    private var fpsItems: [Int: NSMenuItem] = [:]
    private var paletteItems: [Int: NSMenuItem] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        if defaults.object(forKey: keyFPS) == nil {
            defaults.set(30, forKey: keyFPS)
        }
        if defaults.object(forKey: keyMusicReactive) == nil {
            defaults.set(true, forKey: keyMusicReactive)
        }
        setupMenuBar()
        setupWindows()
        applyStateToViews()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        batteryTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.applyStateToViews()
            self?.refreshMenuUI()
        }
    }

    private func isOnBatteryPower() -> Bool {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(snapshot)?.takeRetainedValue() as String? else {
            return false
        }
        return type == kIOPSBatteryPowerValue
    }

    private var effectivePaused: Bool {
        return isUserPaused || (pauseOnBattery && isOnBatteryPower())
    }

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            if let img = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Iridescent Fluid") {
                img.isTemplate = true
                button.image = img
            } else {
                button.title = "✦"
            }
            button.toolTip = "Iridescent Fluid Wallpaper (Metal)"
        }

        let menu = NSMenu()

        let status = NSMenuItem(title: "Đang chạy (Metal)", action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        self.statusMenuItem = status

        menu.addItem(.separator())

        let toggleAnim = NSMenuItem(title: "Hiệu ứng động", action: #selector(toggleAnimation), keyEquivalent: "p")
        toggleAnim.target = self
        menu.addItem(toggleAnim)
        self.toggleAnimItem = toggleAnim

        let musicItem = NSMenuItem(title: "Chuyển động theo nhạc", action: #selector(toggleMusicReactive), keyEquivalent: "m")
        musicItem.target = self
        menu.addItem(musicItem)
        self.musicReactiveItem = musicItem

        let fpsMenuItem = NSMenuItem(title: "Giới hạn FPS", action: nil, keyEquivalent: "")
        let fpsSub = NSMenu()
        for (fps, label) in [(60, "60 FPS (Mượt nhất)"), (30, "30 FPS (Tiết kiệm pin)"), (15, "15 FPS (Siêu tiết kiệm)")] {
            let mi = NSMenuItem(title: label, action: #selector(selectFPS(_:)), keyEquivalent: "")
            mi.target = self
            mi.tag = fps
            fpsSub.addItem(mi)
            fpsItems[fps] = mi
        }
        fpsMenuItem.submenu = fpsSub
        menu.addItem(fpsMenuItem)

        let pauseBatt = NSMenuItem(title: "Tự tạm dừng khi dùng pin", action: #selector(togglePauseOnBattery), keyEquivalent: "b")
        pauseBatt.target = self
        menu.addItem(pauseBatt)
        self.pauseBatteryItem = pauseBatt

        let palMenuItem = NSMenuItem(title: "Bảng màu", action: nil, keyEquivalent: "")
        let palSub = NSMenu()
        for (idx, pal) in FluidPalette.all.enumerated() {
            let mi = NSMenuItem(title: pal.name, action: #selector(selectPalette(_:)), keyEquivalent: "")
            mi.target = self
            mi.tag = idx
            palSub.addItem(mi)
            paletteItems[idx] = mi
        }
        palMenuItem.submenu = palSub
        menu.addItem(palMenuItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Thoát hình nền động", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        item.menu = menu
        self.statusItem = item
        refreshMenuUI()
    }

    private func refreshMenuUI() {
        let paused = effectivePaused
        if isUserPaused {
            statusMenuItem?.title = "Metal • Đang tạm dừng"
        } else if pauseOnBattery && isOnBatteryPower() {
            statusMenuItem?.title = "Metal • Tạm dừng (đang dùng pin)"
        } else if musicReactive {
            let audioState = audioMonitor.isRunning
                ? "Theo nhạc"
                : (audioMonitor.lastError ?? "Chưa cấp quyền Audio")
            statusMenuItem?.title = "Metal • \(targetFPS) FPS • \(audioState)"
        } else {
            statusMenuItem?.title = "Metal • Đang chạy (\(targetFPS) FPS)"
        }

        toggleAnimItem?.state = isUserPaused ? .off : .on
        musicReactiveItem?.state = musicReactive ? .on : .off
        pauseBatteryItem?.state = pauseOnBattery ? .on : .off

        for (fps, mi) in fpsItems {
            mi.state = (fps == targetFPS) ? .on : .off
        }
        for (idx, mi) in paletteItems {
            mi.state = (idx == paletteIndex) ? .on : .off
        }
        if let button = statusItem?.button {
            button.appearsDisabled = paused
        }
    }

    @objc private func toggleAnimation() {
        isUserPaused.toggle()
        if !effectivePaused {
            renderers.forEach { $0.resetClock() }
        }
        applyStateToViews()
        refreshMenuUI()
    }

    @objc private func toggleMusicReactive() {
        musicReactive.toggle()
        applyStateToViews()
        refreshMenuUI()
    }

    @objc private func selectFPS(_ sender: NSMenuItem) {
        targetFPS = sender.tag
        applyStateToViews()
        refreshMenuUI()
    }

    @objc private func togglePauseOnBattery() {
        pauseOnBattery.toggle()
        if !effectivePaused {
            renderers.forEach { $0.resetClock() }
        }
        applyStateToViews()
        refreshMenuUI()
    }

    @objc private func selectPalette(_ sender: NSMenuItem) {
        paletteIndex = sender.tag
        applyStateToViews()
        refreshMenuUI()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    @objc private func screensChanged() {
        for w in windows {
            w.close()
        }
        windows.removeAll()
        mtkViews.removeAll()
        renderers.removeAll()
        setupWindows()
        applyStateToViews()
    }

    private func setupWindows() {
        guard let device = MTLCreateSystemDefaultDevice() else { return }

        for screen in NSScreen.screens {
            let window = NSWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            window.ignoresMouseEvents = true
            window.isOpaque = true
            window.backgroundColor = NSColor(red: 0.07, green: 0.07, blue: 0.07, alpha: 1.0)
            window.hasShadow = false

            let mv = MTKView(frame: window.contentView!.bounds, device: device)
            mv.autoresizingMask = [.width, .height]
            mv.enableSetNeedsDisplay = false
            mv.autoResizeDrawable = false
            mv.drawableSize = CGSize(width: max(screen.frame.width, 1), height: max(screen.frame.height, 1))
            window.contentView?.addSubview(mv)

            if let renderer = FluidMetalRenderer(mtkView: mv) {
                renderer.audioLevelProvider = { [weak self] in
                    guard let self = self, self.musicReactive else { return (0.0, 0.0, 0.0) }
                    return self.audioMonitor.currentLevels
                }
                renderers.append(renderer)
            }
            mtkViews.append(mv)

            window.orderBack(nil)
            windows.append(window)
        }
    }

    private func applyStateToViews() {
        let paused = effectivePaused
        if !paused && musicReactive {
            _ = audioMonitor.start()
        } else {
            audioMonitor.stop()
        }
        for r in renderers {
            r.paletteIndex = paletteIndex
        }
        for mv in mtkViews {
            mv.preferredFramesPerSecond = targetFPS
            mv.isPaused = paused
        }
    }
}

@main
enum IridescentFluidWallpaperMain {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = DesktopWallpaperAppDelegate()
        app.delegate = delegate
        app.run()
    }
}
