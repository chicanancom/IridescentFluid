import Cocoa
import Metal
import MetalKit
import simd

struct FluidUniforms {
    var resolution: SIMD2<Float>
    var mouse: SIMD2<Float>
    var time: Float
    var waveScale: Float
    var blur: Float
    var darkness: Float
    var grain: Float
    var iridescence: Float
    var audioBass: Float
    var audioMid: Float
    var c0: SIMD4<Float>
    var c1: SIMD4<Float>
    var c2: SIMD4<Float>
    var c3: SIMD4<Float>
    var c4: SIMD4<Float>
}

struct FluidPalette {
    let name: String
    let c0: SIMD4<Float>
    let c1: SIMD4<Float>
    let c2: SIMD4<Float>
    let c3: SIMD4<Float>
    let c4: SIMD4<Float>

    static let all: [FluidPalette] = [
        FluidPalette(
            name: "Iridescent Silk",
            c0: SIMD4<Float>(0.51, 0.52, 0.78, 1.0),
            c1: SIMD4<Float>(0.68, 0.94, 0.97, 1.0),
            c2: SIMD4<Float>(0.22, 0.42, 0.82, 1.0),
            c3: SIMD4<Float>(0.10, 0.72, 0.34, 1.0),
            c4: SIMD4<Float>(0.80, 0.24, 0.18, 1.0)
        ),
        FluidPalette(
            name: "Emerald Neon Wave",
            c0: SIMD4<Float>(0.08, 0.09, 0.14, 1.0),
            c1: SIMD4<Float>(0.45, 0.98, 0.85, 1.0),
            c2: SIMD4<Float>(0.11, 0.84, 0.38, 1.0),
            c3: SIMD4<Float>(0.05, 0.55, 0.85, 1.0),
            c4: SIMD4<Float>(0.95, 0.25, 0.55, 1.0)
        ),
        FluidPalette(
            name: "Solar Coral Silk",
            c0: SIMD4<Float>(0.35, 0.16, 0.52, 1.0),
            c1: SIMD4<Float>(0.99, 0.88, 0.65, 1.0),
            c2: SIMD4<Float>(0.92, 0.32, 0.42, 1.0),
            c3: SIMD4<Float>(0.96, 0.55, 0.18, 1.0),
            c4: SIMD4<Float>(0.25, 0.65, 0.92, 1.0)
        ),
        FluidPalette(
            name: "Midnight Prism",
            c0: SIMD4<Float>(0.14, 0.18, 0.38, 1.0),
            c1: SIMD4<Float>(0.75, 0.92, 1.00, 1.0),
            c2: SIMD4<Float>(0.24, 0.48, 0.92, 1.0),
            c3: SIMD4<Float>(0.62, 0.42, 0.92, 1.0),
            c4: SIMD4<Float>(0.92, 0.42, 0.72, 1.0)
        )
    ]
}

final class FluidMetalRenderer: NSObject, MTKViewDelegate {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let pipelineState: MTLRenderPipelineState

    var paletteIndex: Int = 0
    var waveScale: Float = 1.0
    var blur: Float = 0.75
    var darkness: Float = 0.55
    var grain: Float = 0.10
    var speed: Float = 1.0
    var iridescence: Float = 1.0
    var audioLevelProvider: (() -> (bass: Float, mid: Float, beat: Float))?

    private var smoothBass: Float = 0.0
    private var smoothMid: Float = 0.0
    private var smoothBeat: Float = 0.0

    private var currentC0 = FluidPalette.all[0].c0
    private var currentC1 = FluidPalette.all[0].c1
    private var currentC2 = FluidPalette.all[0].c2
    private var currentC3 = FluidPalette.all[0].c3
    private var currentC4 = FluidPalette.all[0].c4

    private var lastTimestamp: CFTimeInterval = CACurrentMediaTime()
    private var accumulatedTime: Float = 0.0

    init?(mtkView: MTKView) {
        guard let device = mtkView.device ?? MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else {
            return nil
        }

        let bundle = Bundle(for: FluidMetalRenderer.self)
        guard let metalURL = bundle.url(forResource: "IridescentFluid", withExtension: "metal"),
              let source = try? String(contentsOf: metalURL, encoding: .utf8),
              let library = try? device.makeLibrary(source: source, options: nil),
              let vertexFn = library.makeFunction(name: "vertex_main"),
              let fragmentFn = library.makeFunction(name: "fragment_main") else {
            return nil
        }

        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = vertexFn
        desc.fragmentFunction = fragmentFn
        desc.colorAttachments[0].pixelFormat = mtkView.colorPixelFormat

        guard let pso = try? device.makeRenderPipelineState(descriptor: desc) else {
            return nil
        }

        self.device = device
        self.commandQueue = queue
        self.pipelineState = pso
        super.init()

        mtkView.device = device
        mtkView.delegate = self
        mtkView.clearColor = MTLClearColor(red: 0.07, green: 0.07, blue: 0.07, alpha: 1.0)
        mtkView.framebufferOnly = true
    }

    func resetClock() {
        lastTimestamp = CACurrentMediaTime()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = Float(min(max(now - lastTimestamp, 0.0), 0.2))
        lastTimestamp = now

        let targetAudio = audioLevelProvider?() ?? (bass: 0.0, mid: 0.0, beat: 0.0)
        smoothBass = smoothBass * 0.60 + targetAudio.bass * 0.40
        smoothMid = smoothMid * 0.65 + targetAudio.mid * 0.35
        smoothBeat = smoothBeat * 0.55 + targetAudio.beat * 0.45

        let hasAudio = (smoothBass > 0.015 || smoothMid > 0.015 || smoothBeat > 0.015)
        let dynamicSpeed = hasAudio
            ? speed * (0.25 + smoothBeat * 4.8 + smoothBass * 1.4)
            : speed
        accumulatedTime += dt * dynamicSpeed

        let idx = max(0, min(FluidPalette.all.count - 1, paletteIndex))
        let target = FluidPalette.all[idx]
        let factor: Float = 0.07
        currentC0 = simd_mix(currentC0, target.c0, SIMD4<Float>(repeating: factor))
        currentC1 = simd_mix(currentC1, target.c1, SIMD4<Float>(repeating: factor))
        currentC2 = simd_mix(currentC2, target.c2, SIMD4<Float>(repeating: factor))
        currentC3 = simd_mix(currentC3, target.c3, SIMD4<Float>(repeating: factor))
        currentC4 = simd_mix(currentC4, target.c4, SIMD4<Float>(repeating: factor))

        guard let descriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
            return
        }

        let w = Float(max(view.drawableSize.width, 1.0))
        let h = Float(max(view.drawableSize.height, 1.0))

        var uniforms = FluidUniforms(
            resolution: SIMD2<Float>(w, h),
            mouse: .zero,
            time: accumulatedTime,
            waveScale: waveScale,
            blur: blur,
            darkness: darkness,
            grain: grain,
            iridescence: iridescence,
            audioBass: min(smoothBass + smoothBeat * 0.85, 1.8),
            audioMid: min(smoothMid + smoothBeat * 0.4, 1.8),
            c0: currentC0,
            c1: currentC1,
            c2: currentC2,
            c3: currentC3,
            c4: currentC4
        )

        encoder.setRenderPipelineState(pipelineState)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<FluidUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
        encoder.endEncoding()

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}
