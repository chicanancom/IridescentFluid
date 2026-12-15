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
        ),
        FluidPalette(
            name: "Aurora Borealis",
            c0: SIMD4<Float>(0.05, 0.10, 0.22, 1.0),
            c1: SIMD4<Float>(0.68, 1.00, 0.88, 1.0),
            c2: SIMD4<Float>(0.08, 0.78, 0.56, 1.0),
            c3: SIMD4<Float>(0.18, 0.62, 0.92, 1.0),
            c4: SIMD4<Float>(0.58, 0.28, 0.88, 1.0)
        ),
        FluidPalette(
            name: "Cyberpunk Sunset",
            c0: SIMD4<Float>(0.16, 0.05, 0.24, 1.0),
            c1: SIMD4<Float>(1.00, 0.78, 0.45, 1.0),
            c2: SIMD4<Float>(0.95, 0.16, 0.52, 1.0),
            c3: SIMD4<Float>(0.48, 0.18, 0.92, 1.0),
            c4: SIMD4<Float>(0.12, 0.88, 0.95, 1.0)
        ),
        FluidPalette(
            name: "Rose Gold Velvet",
            c0: SIMD4<Float>(0.18, 0.11, 0.14, 1.0),
            c1: SIMD4<Float>(0.99, 0.89, 0.82, 1.0),
            c2: SIMD4<Float>(0.85, 0.52, 0.50, 1.0),
            c3: SIMD4<Float>(0.64, 0.42, 0.58, 1.0),
            c4: SIMD4<Float>(0.92, 0.66, 0.38, 1.0)
        ),
        FluidPalette(
            name: "Ocean Bioluminescence",
            c0: SIMD4<Float>(0.03, 0.09, 0.20, 1.0),
            c1: SIMD4<Float>(0.55, 0.98, 1.00, 1.0),
            c2: SIMD4<Float>(0.06, 0.38, 0.82, 1.0),
            c3: SIMD4<Float>(0.08, 0.82, 0.72, 1.0),
            c4: SIMD4<Float>(0.86, 0.28, 0.68, 1.0)
        ),
        FluidPalette(
            name: "Sakura Mist",
            c0: SIMD4<Float>(0.22, 0.16, 0.34, 1.0),
            c1: SIMD4<Float>(1.00, 0.90, 0.95, 1.0),
            c2: SIMD4<Float>(0.95, 0.52, 0.68, 1.0),
            c3: SIMD4<Float>(0.66, 0.56, 0.92, 1.0),
            c4: SIMD4<Float>(0.45, 0.78, 0.98, 1.0)
        ),
        FluidPalette(
            name: "Obsidian & Gold",
            c0: SIMD4<Float>(0.06, 0.06, 0.08, 1.0),
            c1: SIMD4<Float>(1.00, 0.86, 0.46, 1.0),
            c2: SIMD4<Float>(0.78, 0.52, 0.18, 1.0),
            c3: SIMD4<Float>(0.14, 0.48, 0.42, 1.0),
            c4: SIMD4<Float>(0.74, 0.20, 0.22, 1.0)
        )
    ]
}

final class FluidMetalRenderer: NSObject, MTKViewDelegate {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let wavePipeline: MTLRenderPipelineState
    private let compositePipeline: MTLRenderPipelineState
    private var waveTexture: MTLTexture?

    var waveDrawableSize: CGSize = .zero
    var paletteIndex: Int = 0
    var waveScale: Float = 1.0
    var blur: Float = 0.75
    var darkness: Float = 0.55
    var grain: Float = 0.0
    var speed: Float = 1.0
    var iridescence: Float = 1.0
    var audioLevelProvider: (() -> (primary: Float, accent: Float, onset: Float))?

    private var smoothPrimary: Float = 0.0
    private var smoothAccent: Float = 0.0
    private var smoothOnset: Float = 0.0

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
              let waveFn = library.makeFunction(name: "fragment_wave"),
              let compositeFn = library.makeFunction(name: "fragment_composite") else {
            return nil
        }

        let waveDesc = MTLRenderPipelineDescriptor()
        waveDesc.vertexFunction = vertexFn
        waveDesc.fragmentFunction = waveFn
        waveDesc.colorAttachments[0].pixelFormat = mtkView.colorPixelFormat

        let compDesc = MTLRenderPipelineDescriptor()
        compDesc.vertexFunction = vertexFn
        compDesc.fragmentFunction = compositeFn
        compDesc.colorAttachments[0].pixelFormat = mtkView.colorPixelFormat

        guard let wavePSO = try? device.makeRenderPipelineState(descriptor: waveDesc),
              let compPSO = try? device.makeRenderPipelineState(descriptor: compDesc) else {
            return nil
        }

        self.device = device
        self.commandQueue = queue
        self.wavePipeline = wavePSO
        self.compositePipeline = compPSO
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

    private func ensureWaveTexture(width: Int, height: Int, format: MTLPixelFormat) -> MTLTexture? {
        if let tex = waveTexture, tex.width == width, tex.height == height, tex.pixelFormat == format {
            return tex
        }
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: format,
            width: max(width, 1),
            height: max(height, 1),
            mipmapped: false
        )
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = .private
        let tex = device.makeTexture(descriptor: desc)
        waveTexture = tex
        return tex
    }

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = Float(min(max(now - lastTimestamp, 0.0), 0.2))
        lastTimestamp = now

        let targetAudio = audioLevelProvider?() ?? (primary: 0.0, accent: 0.0, onset: 0.0)
        smoothPrimary = smoothPrimary * 0.78 + targetAudio.primary * 0.34
        smoothAccent = smoothAccent * 0.80 + targetAudio.accent * 0.30
        smoothOnset = smoothOnset * 0.78 + targetAudio.onset * 0.22

        let hasAudio = (smoothPrimary > 0.015 || smoothAccent > 0.015 || smoothOnset > 0.015)
        let dynamicSpeed = hasAudio
            ? speed * (0.70 + smoothOnset * 1.4 + smoothPrimary * 0.9)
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

        let targetWaveSize = (waveDrawableSize.width >= 1 && waveDrawableSize.height >= 1)
            ? waveDrawableSize
            : view.drawableSize
        let waveW = max(Int(targetWaveSize.width), 1)
        let waveH = max(Int(targetWaveSize.height), 1)

        guard let waveTex = ensureWaveTexture(width: waveW, height: waveH, format: view.colorPixelFormat),
              let compDescriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            return
        }

        // Pass 1: Render fluid waves at Wave GPU resolution
        let wavePass = MTLRenderPassDescriptor()
        wavePass.colorAttachments[0].texture = waveTex
        wavePass.colorAttachments[0].loadAction = .dontCare
        wavePass.colorAttachments[0].storeAction = .store

        var waveUniforms = FluidUniforms(
            resolution: SIMD2<Float>(Float(waveW), Float(waveH)),
            mouse: .zero,
            time: accumulatedTime,
            waveScale: waveScale,
            blur: blur,
            darkness: darkness,
            grain: grain,
            iridescence: iridescence,
            audioBass: min(smoothPrimary * 0.45 + smoothOnset * 0.35, 0.75),
            audioMid: min(smoothAccent * 0.45 + smoothOnset * 0.20, 0.75),
            c0: currentC0,
            c1: currentC1,
            c2: currentC2,
            c3: currentC3,
            c4: currentC4
        )

        if let waveEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: wavePass) {
            waveEncoder.setRenderPipelineState(wavePipeline)
            waveEncoder.setFragmentBytes(&waveUniforms, length: MemoryLayout<FluidUniforms>.stride, index: 0)
            waveEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
            waveEncoder.endEncoding()
        }

        // Pass 2: Composite wave texture + Film Grain at Grain GPU resolution
        let outW = Float(max(view.drawableSize.width, 1.0))
        let outH = Float(max(view.drawableSize.height, 1.0))
        var compUniforms = waveUniforms
        compUniforms.resolution = SIMD2<Float>(outW, outH)

        if let compEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: compDescriptor) {
            compEncoder.setRenderPipelineState(compositePipeline)
            compEncoder.setFragmentTexture(waveTex, index: 0)
            compEncoder.setFragmentBytes(&compUniforms, length: MemoryLayout<FluidUniforms>.stride, index: 0)
            compEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
            compEncoder.endEncoding()
        }

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}
