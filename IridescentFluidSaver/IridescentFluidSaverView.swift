import Cocoa
import ScreenSaver
import MetalKit

private final class NonInteractiveMTKView: MTKView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        return nil
    }
}

@objc(IridescentFluidSaverView)
public final class IridescentFluidSaverView: ScreenSaverView {
    private var mtkView: NonInteractiveMTKView?
    private var renderer: FluidMetalRenderer?

    public override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        commonInit()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        animationTimeInterval = 1.0 / 30.0
        wantsLayer = true
        layer?.backgroundColor = NSColor(red: 0.07, green: 0.07, blue: 0.07, alpha: 1.0).cgColor

        let mv = NonInteractiveMTKView(frame: bounds, device: MTLCreateSystemDefaultDevice())
        mv.autoresizingMask = [.width, .height]
        mv.preferredFramesPerSecond = 30
        mv.enableSetNeedsDisplay = false
        mv.isPaused = true

        // Render at 1x logical resolution for crisp smooth waves and low power
        mv.autoResizeDrawable = false
        mv.drawableSize = CGSize(width: max(bounds.width, 1), height: max(bounds.height, 1))

        addSubview(mv)
        self.mtkView = mv
        self.renderer = FluidMetalRenderer(mtkView: mv)
    }

    public override func layout() {
        super.layout()
        mtkView?.drawableSize = CGSize(width: max(bounds.width, 1), height: max(bounds.height, 1))
    }

    public override func startAnimation() {
        super.startAnimation()
        renderer?.resetClock()
        mtkView?.isPaused = false
    }

    public override func stopAnimation() {
        super.stopAnimation()
        mtkView?.isPaused = true
    }

    public override var hasConfigureSheet: Bool {
        return false
    }

    public override var configureSheet: NSWindow? {
        return nil
    }
}
