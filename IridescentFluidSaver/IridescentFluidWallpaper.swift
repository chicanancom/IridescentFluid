import Cocoa
import MetalKit
import IOKit.ps

final class DesktopWallpaperAppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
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
    private let keyAutoCyclePalette = "autoCyclePalette"
    private let keyMusicReactive = "musicReactive"
    private let keyMusicMode = "musicMode" // 1 = Bass (default), 0 = Vocal
    private let keyGrain = "filmGrain"
    private let keyRenderScale = "renderScale"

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

    private var autoCyclePalette: Bool {
        get { defaults.bool(forKey: keyAutoCyclePalette) }
        set { defaults.set(newValue, forKey: keyAutoCyclePalette) }
    }

    private var musicReactive: Bool {
        get { defaults.bool(forKey: keyMusicReactive) }
        set { defaults.set(newValue, forKey: keyMusicReactive) }
    }

    private var musicMode: Int {
        get {
            if defaults.object(forKey: keyMusicMode) == nil { return 1 }
            return defaults.integer(forKey: keyMusicMode)
        }
        set { defaults.set(newValue, forKey: keyMusicMode) }
    }

    private var filmGrain: Bool {
        get { defaults.bool(forKey: keyGrain) }
        set { defaults.set(newValue, forKey: keyGrain) }
    }

    private var renderScale: Double {
        get {
            let v = defaults.double(forKey: keyRenderScale)
            return v > 0 ? min(max(v, 0.3), 1.0) : 0.6
        }
        set { defaults.set(min(max(newValue, 0.3), 1.0), forKey: keyRenderScale) }
    }

    private var statusMenuItem: NSMenuItem?
    private var toggleAnimItem: NSMenuItem?
    private var musicReactiveItem: NSMenuItem?
    private var musicModeItems: [Int: NSMenuItem] = [:]
    private var grainItem: NSMenuItem?
    private var pauseBatteryItem: NSMenuItem?
    private var scaleLabel: NSTextField?
    private var scaleSlider: NSSlider?
    private var isMenuOpen = false
    private var fpsItems: [Int: NSMenuItem] = [:]
    private var paletteItems: [Int: NSMenuItem] = [:]
    private var autoCycleItem: NSMenuItem?
    private var cycleTickCount = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        if defaults.object(forKey: keyFPS) == nil {
            defaults.set(30, forKey: keyFPS)
        }
        if defaults.object(forKey: keyMusicReactive) == nil {
            defaults.set(true, forKey: keyMusicReactive)
        }
        if defaults.object(forKey: keyRenderScale) == nil {
            defaults.set(0.6, forKey: keyRenderScale)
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

        batteryTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if self.autoCyclePalette && !self.effectivePaused {
                self.paletteIndex = (self.paletteIndex + 1) % FluidPalette.all.count
            }
            self.applyStateToViews()
            self.refreshMenuUI()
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

        let modeMenuItem = NSMenuItem(title: "Kiểu bắt nhạc", action: nil, keyEquivalent: "")
        let modeSub = NSMenu()
        for (tag, label) in [(0, "Vocal"), (1, "Bass")] {
            let mi = NSMenuItem(title: label, action: #selector(selectMusicMode(_:)), keyEquivalent: "")
            mi.target = self
            mi.tag = tag
            modeSub.addItem(mi)
            musicModeItems[tag] = mi
        }
        modeMenuItem.submenu = modeSub
        menu.addItem(modeMenuItem)

        let fpsMenuItem = NSMenuItem(title: "Giới hạn FPS", action: nil, keyEquivalent: "")
        let fpsSub = NSMenu()
        for (fps, label) in [(60, "60 FPS"), (30, "30 FPS"), (15, "15 FPS")] {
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

        let grainMenu = NSMenuItem(title: "Film Grain", action: #selector(toggleFilmGrain), keyEquivalent: "g")
        grainMenu.target = self
        menu.addItem(grainMenu)
        self.grainItem = grainMenu

        let palMenuItem = NSMenuItem(title: "Bảng màu", action: nil, keyEquivalent: "")
        let palSub = NSMenu()
        let autoCycle = NSMenuItem(title: "Tự đổi màu (3s)", action: #selector(toggleAutoCyclePalette), keyEquivalent: "")
        autoCycle.target = self
        palSub.addItem(autoCycle)
        self.autoCycleItem = autoCycle
        palSub.addItem(.separator())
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

        let scaleContainer = NSView(frame: NSRect(x: 0, y: 0, width: 230, height: 74))
        let label = NSTextField(labelWithString: "Độ phân giải GPU: \(Int(round(renderScale * 100)))%")
        label.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        label.textColor = .labelColor
        label.frame = NSRect(x: 16, y: 50, width: 198, height: 16)
        scaleContainer.addSubview(label)
        self.scaleLabel = label

        let slider = NSSlider(value: renderScale, minValue: 0.3, maxValue: 1.0, target: self, action: #selector(renderScaleChanged(_:)))
        slider.frame = NSRect(x: 16, y: 27, width: 198, height: 20)
        slider.isContinuous = true
        scaleContainer.addSubview(slider)
        self.scaleSlider = slider

        let presets: [(String, Int, CGFloat)] = [("30%", 30, 16), ("60%", 60, 84), ("100%", 100, 152)]
        for (title, pct, xPos) in presets {
            let btn = NSButton(title: title, target: self, action: #selector(selectScalePreset(_:)))
            btn.bezelStyle = .rounded
            btn.controlSize = .small
            btn.tag = pct
            btn.frame = NSRect(x: xPos, y: 3, width: 62, height: 20)
            scaleContainer.addSubview(btn)
        }

        let scaleItem = NSMenuItem()
        scaleItem.view = scaleContainer
        menu.addItem(scaleItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Thoát hình nền động", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        menu.delegate = self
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
            let modeLabel = (musicMode == 0) ? "Theo lời" : "Theo bass"
            let audioState = audioMonitor.isRunning
                ? modeLabel
                : (audioMonitor.lastError ?? "Chưa cấp quyền Audio")
            statusMenuItem?.title = "Metal • \(targetFPS) FPS • \(audioState)"
        } else {
            statusMenuItem?.title = "Metal • Đang chạy (\(targetFPS) FPS)"
        }

        toggleAnimItem?.state = isUserPaused ? .off : .on
        musicReactiveItem?.state = musicReactive ? .on : .off
        for (tag, mi) in musicModeItems {
            mi.state = (tag == musicMode) ? .on : .off
        }
        pauseBatteryItem?.state = pauseOnBattery ? .on : .off
        grainItem?.state = filmGrain ? .on : .off

        for (fps, mi) in fpsItems {
            mi.state = (fps == targetFPS) ? .on : .off
        }
        for (idx, mi) in paletteItems {
            mi.state = (idx == paletteIndex) ? .on : .off
        }
        autoCycleItem?.state = autoCyclePalette ? .on : .off
        scaleLabel?.stringValue = "Độ phân giải GPU: \(Int(round(renderScale * 100)))%"
        if !isMenuOpen {
            scaleSlider?.doubleValue = renderScale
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

    @objc private func selectMusicMode(_ sender: NSMenuItem) {
        musicMode = sender.tag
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

    @objc private func toggleFilmGrain() {
        filmGrain.toggle()
        applyStateToViews()
        refreshMenuUI()
    }

    @objc private func selectPalette(_ sender: NSMenuItem) {
        paletteIndex = sender.tag
        cycleTickCount = 0
        applyStateToViews()
        refreshMenuUI()
    }

    @objc private func toggleAutoCyclePalette() {
        autoCyclePalette.toggle()
        cycleTickCount = 0
        refreshMenuUI()
    }

    func menuWillOpen(_ menu: NSMenu) {
        isMenuOpen = true
        scaleSlider?.doubleValue = renderScale
        scaleLabel?.stringValue = "Độ phân giải GPU: \(Int(round(renderScale * 100)))%"
    }

    func menuDidClose(_ menu: NSMenu) {
        isMenuOpen = false
    }

    @objc private func renderScaleChanged(_ sender: NSSlider) {
        renderScale = sender.doubleValue
        scaleLabel?.stringValue = "Độ phân giải GPU: \(Int(round(renderScale * 100)))%"
        updateDrawableSizes()
    }

    @objc private func selectScalePreset(_ sender: NSButton) {
        renderScale = Double(sender.tag) / 100.0
        scaleSlider?.doubleValue = renderScale
        scaleLabel?.stringValue = "Độ phân giải GPU: \(sender.tag)%"
        updateDrawableSizes()
    }

    private func updateDrawableSizes() {
        for mv in mtkViews {
            if let screen = mv.window?.screen {
                mv.drawableSize = CGSize(
                    width: max(screen.frame.width * renderScale, 1),
                    height: max(screen.frame.height * renderScale, 1)
                )
            }
        }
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
            mv.drawableSize = CGSize(
                width: max(screen.frame.width * renderScale, 1),
                height: max(screen.frame.height * renderScale, 1)
            )
            window.contentView?.addSubview(mv)

            if let renderer = FluidMetalRenderer(mtkView: mv) {
                renderer.audioLevelProvider = { [weak self] in
                    guard let self = self, self.musicReactive else { return (0.0, 0.0, 0.0) }
                    let lvl = self.audioMonitor.currentLevels
                    if self.musicMode == 0 {
                        return (primary: lvl.vocal, accent: lvl.vocal, onset: lvl.vocalOnset)
                    } else {
                        return (primary: lvl.bass, accent: lvl.vocal, onset: lvl.beat)
                    }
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
            r.grain = filmGrain ? 0.10 : 0.0
        }
        for mv in mtkViews {
            if let screen = mv.window?.screen {
                mv.drawableSize = CGSize(
                    width: max(screen.frame.width * renderScale, 1),
                    height: max(screen.frame.height * renderScale, 1)
                )
            }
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
