import Cocoa
import MetalKit
import IOKit.ps

final class DesktopWallpaperAppDelegate: NSObject, NSApplicationDelegate {
    private var windows: [NSWindow] = []
    private var mtkViews: [MTKView] = []
    private var renderers: [FluidMetalRenderer] = []
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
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
    private let keyGrainScale = "grainScale"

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

    private var grainScale: Double {
        get {
            let v = defaults.double(forKey: keyGrainScale)
            return v > 0 ? min(max(v, 0.3), 1.0) : 0.8
        }
        set { defaults.set(min(max(newValue, 0.3), 1.0), forKey: keyGrainScale) }
    }

    // Popover UI controls
    private var statusLabel: NSTextField?
    private var animCheck: NSButton?
    private var musicCheck: NSButton?
    private var musicModePopup: NSPopUpButton?
    private var fpsPopup: NSPopUpButton?
    private var batteryCheck: NSButton?
    private var palettePopup: NSPopUpButton?
    private var autoCycleCheck: NSButton?
    private var grainCheck: NSButton?
    private var waveScaleLabel: NSTextField?
    private var waveScaleSlider: NSSlider?
    private var grainScaleLabel: NSTextField?
    private var grainScaleSlider: NSSlider?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if defaults.object(forKey: keyFPS) == nil { defaults.set(30, forKey: keyFPS) }
        if defaults.object(forKey: keyMusicReactive) == nil { defaults.set(true, forKey: keyMusicReactive) }
        if defaults.object(forKey: keyRenderScale) == nil { defaults.set(0.6, forKey: keyRenderScale) }
        if defaults.object(forKey: keyGrainScale) == nil { defaults.set(0.8, forKey: keyGrainScale) }

        setupStatusItemAndPopover()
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
            self.refreshUI()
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

    private func setupStatusItemAndPopover() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            if let img = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Iridescent Fluid") {
                img.isTemplate = true
                button.image = img
            } else {
                button.title = "✦"
            }
            button.toolTip = "Iridescent Fluid Wallpaper (Metal)"
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
        self.statusItem = item

        let vc = NSViewController()
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 270, height: 372))

        var y: CGFloat = 342
        let status = NSTextField(labelWithString: "Metal • 30 FPS")
        status.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        status.textColor = .secondaryLabelColor
        status.frame = NSRect(x: 16, y: y, width: 238, height: 16)
        root.addSubview(status)
        self.statusLabel = status

        y -= 10
        root.addSubview(makeSeparator(y: y))

        y -= 26
        let animBtn = makeCheckbox("Hiệu ứng động", y: y, action: #selector(toggleAnimation))
        root.addSubview(animBtn)
        self.animCheck = animBtn

        y -= 24
        let musicBtn = makeCheckbox("Chuyển động theo nhạc", y: y, action: #selector(toggleMusicReactive))
        root.addSubview(musicBtn)
        self.musicCheck = musicBtn

        y -= 28
        root.addSubview(makeRowLabel("Kiểu bắt nhạc:", y: y + 3))
        let modePop = NSPopUpButton(frame: NSRect(x: 126, y: y, width: 128, height: 24), pullsDown: false)
        modePop.addItems(withTitles: ["Theo lời (Vocal)", "Theo bass (Beat)"])
        modePop.target = self
        modePop.action = #selector(musicModeChanged(_:))
        root.addSubview(modePop)
        self.musicModePopup = modePop

        y -= 28
        root.addSubview(makeRowLabel("Giới hạn FPS:", y: y + 3))
        let fpsPop = NSPopUpButton(frame: NSRect(x: 126, y: y, width: 128, height: 24), pullsDown: false)
        fpsPop.addItems(withTitles: ["60 FPS", "30 FPS", "15 FPS"])
        fpsPop.target = self
        fpsPop.action = #selector(fpsChanged(_:))
        root.addSubview(fpsPop)
        self.fpsPopup = fpsPop

        y -= 26
        let battBtn = makeCheckbox("Tự tạm dừng khi dùng pin", y: y, action: #selector(togglePauseOnBattery))
        root.addSubview(battBtn)
        self.batteryCheck = battBtn

        y -= 28
        root.addSubview(makeRowLabel("Bảng màu:", y: y + 3))
        let palPop = NSPopUpButton(frame: NSRect(x: 100, y: y, width: 154, height: 24), pullsDown: false)
        palPop.addItems(withTitles: FluidPalette.all.map { $0.name })
        palPop.target = self
        palPop.action = #selector(paletteChanged(_:))
        root.addSubview(palPop)
        self.palettePopup = palPop

        y -= 24
        let cycleBtn = makeCheckbox("Tự đổi màu mượt (3s)", y: y, action: #selector(toggleAutoCyclePalette))
        root.addSubview(cycleBtn)
        self.autoCycleCheck = cycleBtn

        y -= 10
        root.addSubview(makeSeparator(y: y))

        y -= 26
        let grainBtn = makeCheckbox("Film Grain", y: y, action: #selector(toggleFilmGrain))
        root.addSubview(grainBtn)
        self.grainCheck = grainBtn

        y -= 22
        let wLabel = NSTextField(labelWithString: "GPU Sóng: 60%")
        wLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        wLabel.frame = NSRect(x: 16, y: y, width: 238, height: 16)
        root.addSubview(wLabel)
        self.waveScaleLabel = wLabel

        y -= 22
        let wSlider = NSSlider(value: renderScale, minValue: 0.3, maxValue: 1.0, target: self, action: #selector(renderScaleChanged(_:)))
        wSlider.frame = NSRect(x: 16, y: y, width: 238, height: 20)
        wSlider.isContinuous = true
        root.addSubview(wSlider)
        self.waveScaleSlider = wSlider

        y -= 22
        let gLabel = NSTextField(labelWithString: "GPU Film Grain: 80%")
        gLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        gLabel.frame = NSRect(x: 16, y: y, width: 238, height: 16)
        root.addSubview(gLabel)
        self.grainScaleLabel = gLabel

        y -= 22
        let gSlider = NSSlider(value: grainScale, minValue: 0.3, maxValue: 1.0, target: self, action: #selector(grainScaleChanged(_:)))
        gSlider.frame = NSRect(x: 16, y: y, width: 238, height: 20)
        gSlider.isContinuous = true
        root.addSubview(gSlider)
        self.grainScaleSlider = gSlider

        y -= 12
        root.addSubview(makeSeparator(y: y))

        y -= 30
        let quitBtn = NSButton(title: "Thoát hình nền động", target: self, action: #selector(quitApp))
        quitBtn.bezelStyle = .rounded
        quitBtn.frame = NSRect(x: 16, y: y, width: 238, height: 24)
        root.addSubview(quitBtn)

        vc.view = root
        let pop = NSPopover()
        pop.contentViewController = vc
        pop.contentSize = root.frame.size
        pop.behavior = .transient
        self.popover = pop

        refreshUI()
    }

    private func makeSeparator(y: CGFloat) -> NSBox {
        let box = NSBox(frame: NSRect(x: 16, y: y, width: 238, height: 1))
        box.boxType = .separator
        return box
    }

    private func makeRowLabel(_ text: String, y: CGFloat) -> NSTextField {
        let lbl = NSTextField(labelWithString: text)
        lbl.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        lbl.frame = NSRect(x: 16, y: y, width: 108, height: 16)
        return lbl
    }

    private func makeCheckbox(_ title: String, y: CGFloat, action: Selector) -> NSButton {
        let btn = NSButton(checkboxWithTitle: title, target: self, action: action)
        btn.font = NSFont.systemFont(ofSize: 13, weight: .regular)
        btn.frame = NSRect(x: 16, y: y, width: 238, height: 20)
        return btn
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let pop = popover, let button = statusItem?.button else { return }
        if pop.isShown {
            pop.performClose(sender)
        } else {
            refreshUI()
            pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func refreshUI() {
        let paused = effectivePaused
        if isUserPaused {
            statusLabel?.stringValue = "Metal • Đang tạm dừng"
        } else if pauseOnBattery && isOnBatteryPower() {
            statusLabel?.stringValue = "Metal • Tạm dừng (đang dùng pin)"
        } else if musicReactive {
            let modeLabel = (musicMode == 0) ? "Theo lời" : "Theo bass"
            let audioState = audioMonitor.isRunning
                ? modeLabel
                : (audioMonitor.lastError ?? "Chưa cấp quyền Audio")
            statusLabel?.stringValue = "Metal • \(targetFPS) FPS • \(audioState)"
        } else {
            statusLabel?.stringValue = "Metal • Đang chạy (\(targetFPS) FPS)"
        }

        animCheck?.state = isUserPaused ? .off : .on
        musicCheck?.state = musicReactive ? .on : .off
        musicModePopup?.selectItem(at: musicMode == 0 ? 0 : 1)

        let fpsIdx: Int
        switch targetFPS {
        case 60: fpsIdx = 0
        case 15: fpsIdx = 2
        default: fpsIdx = 1
        }
        fpsPopup?.selectItem(at: fpsIdx)

        batteryCheck?.state = pauseOnBattery ? .on : .off
        let safePal = max(0, min(FluidPalette.all.count - 1, paletteIndex))
        palettePopup?.selectItem(at: safePal)
        autoCycleCheck?.state = autoCyclePalette ? .on : .off
        grainCheck?.state = filmGrain ? .on : .off

        waveScaleLabel?.stringValue = "GPU Sóng: \(Int(round(renderScale * 100)))%"
        waveScaleSlider?.doubleValue = renderScale
        grainScaleLabel?.stringValue = "GPU Film Grain: \(Int(round(grainScale * 100)))%"
        grainScaleSlider?.doubleValue = grainScale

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
        refreshUI()
    }

    @objc private func toggleMusicReactive() {
        musicReactive.toggle()
        applyStateToViews()
        refreshUI()
    }

    @objc private func musicModeChanged(_ sender: NSPopUpButton) {
        musicMode = (sender.indexOfSelectedItem == 0) ? 0 : 1
        applyStateToViews()
        refreshUI()
    }

    @objc private func fpsChanged(_ sender: NSPopUpButton) {
        let map = [60, 30, 15]
        let idx = max(0, min(map.count - 1, sender.indexOfSelectedItem))
        targetFPS = map[idx]
        applyStateToViews()
        refreshUI()
    }

    @objc private func togglePauseOnBattery() {
        pauseOnBattery.toggle()
        if !effectivePaused {
            renderers.forEach { $0.resetClock() }
        }
        applyStateToViews()
        refreshUI()
    }

    @objc private func toggleFilmGrain() {
        filmGrain.toggle()
        applyStateToViews()
        refreshUI()
    }

    @objc private func paletteChanged(_ sender: NSPopUpButton) {
        paletteIndex = max(0, sender.indexOfSelectedItem)
        applyStateToViews()
        refreshUI()
    }

    @objc private func toggleAutoCyclePalette() {
        autoCyclePalette.toggle()
        refreshUI()
    }

    @objc private func renderScaleChanged(_ sender: NSSlider) {
        renderScale = sender.doubleValue
        waveScaleLabel?.stringValue = "GPU Sóng: \(Int(round(renderScale * 100)))%"
        updateDrawableSizes()
    }

    @objc private func grainScaleChanged(_ sender: NSSlider) {
        grainScale = sender.doubleValue
        grainScaleLabel?.stringValue = "GPU Film Grain: \(Int(round(grainScale * 100)))%"
        updateDrawableSizes()
    }

    private func updateDrawableSizes() {
        let outScale = filmGrain ? grainScale : renderScale
        for (idx, mv) in mtkViews.enumerated() {
            if let screen = mv.window?.screen {
                if idx < renderers.count {
                    renderers[idx].waveDrawableSize = CGSize(
                        width: max(screen.frame.width * renderScale, 1),
                        height: max(screen.frame.height * renderScale, 1)
                    )
                }
                mv.drawableSize = CGSize(
                    width: max(screen.frame.width * outScale, 1),
                    height: max(screen.frame.height * outScale, 1)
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
            let outScale = filmGrain ? grainScale : renderScale
            mv.drawableSize = CGSize(
                width: max(screen.frame.width * outScale, 1),
                height: max(screen.frame.height * outScale, 1)
            )
            window.contentView?.addSubview(mv)

            if let renderer = FluidMetalRenderer(mtkView: mv) {
                renderer.waveDrawableSize = CGSize(
                    width: max(screen.frame.width * renderScale, 1),
                    height: max(screen.frame.height * renderScale, 1)
                )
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
        updateDrawableSizes()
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
