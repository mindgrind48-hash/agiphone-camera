import Foundation
import Metal
import CoreImage
import CoreVideo

public final class AGMetalRenderer: @unchecked Sendable {
    public let device: MTLDevice?
    public let commandQueue: MTLCommandQueue?
    public let ciContext: CIContext
    public let colourSpace: CGColorSpace
    public let workingColourSpace: CGColorSpace
    public let hasMetal: Bool

    private var textureCache: CVMetalTextureCache?
    private var overlayPipeline: MTLComputePipelineState?
    private var tonePipeline: MTLComputePipelineState?
    private var grainPipeline: MTLComputePipelineState?
    private var skinPipeline: MTLComputePipelineState?
    private var stackPipeline: MTLComputePipelineState?

    public init() {
        let mtl = MTLCreateSystemDefaultDevice()
        self.device = mtl
        self.commandQueue = mtl?.makeCommandQueue()
        self.hasMetal = (mtl != nil)

        let displayP3 = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        let extendedLinear = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3) ?? displayP3
        self.colourSpace = displayP3
        self.workingColourSpace = extendedLinear

        let options: [CIContextOption: Any] = [
            .workingColorSpace: extendedLinear,
            .outputColorSpace: displayP3,
            .workingFormat: CIFormat.RGBAh,
            .cacheIntermediates: false,
            .highQualityDownsample: true
        ]

        if let mtl {
            self.ciContext = CIContext(mtlDevice: mtl, options: options)
            var cache: CVMetalTextureCache?
            CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, mtl, nil, &cache)
            self.textureCache = cache
            compileKernels(device: mtl)
        } else {
            self.ciContext = CIContext(options: options)
        }
    }

    private func compileKernels(device: MTLDevice) {
        guard let library = device.makeDefaultLibrary() else {
            AGLogger.metal.warning("Default Metal library unavailable; using Core Image fallback.")
            return
        }
        overlayPipeline = makePipeline(library: library, name: "agFocusPeakingAndZebra")
        tonePipeline = makePipeline(library: library, name: "agFilmicToneMap")
        grainPipeline = makePipeline(library: library, name: "agFilmGrainAndHalation")
        skinPipeline = makePipeline(library: library, name: "agBilateralSkinSmooth")
        stackPipeline = makePipeline(library: library, name: "agLongExposureAccumulate")
    }

    private func makePipeline(library: MTLLibrary, name: String) -> MTLComputePipelineState? {
        guard let fn = library.makeFunction(name: name) else { return nil }
        do {
            return try library.device.makeComputePipelineState(function: fn)
        } catch {
            AGLogger.metal.error("Metal kernel \(name) failed: \(error.localizedDescription)")
            return nil
        }
    }

    /// Thermal-aware preview downscale factor so viewfinder never stalls under heat load.
    public static func thermalPreviewScale(for state: ProcessInfo.ThermalState) -> CGFloat {
        switch state {
        case .nominal: return 1.0
        case .fair: return 0.9
        case .serious: return 0.65
        case .critical: return 0.45
        @unknown default: return 0.75
        }
    }

    /// Applies real GPU focus peaking, zebra stripes, and clipping overlays onto a Metal texture when available.
    public func applyOverlayKernels(
        input: MTLTexture,
        output: MTLTexture,
        settings: AGOverlaySettings,
        phase: Float
    ) {
        guard let queue = commandQueue,
              let pipeline = overlayPipeline,
              let cmd = queue.makeCommandBuffer(),
              let enc = cmd.makeComputeCommandEncoder() else {
            return
        }
        struct Params {
            var peakingEnabled: Float
            var peakingThreshold: Float
            var zebraEnabled: Float
            var zebraThreshold: Float
            var clippingEnabled: Float
            var phase: Float
        }
        var p = Params(
            peakingEnabled: settings.showFocusPeaking ? 1.0 : 0.0,
            peakingThreshold: Float(settings.focusPeakingThreshold),
            zebraEnabled: settings.showZebra ? 1.0 : 0.0,
            zebraThreshold: Float(settings.zebraThreshold),
            clippingEnabled: settings.showClippingWarnings ? 1.0 : 0.0,
            phase: phase
        )
        enc.setComputePipelineState(pipeline)
        enc.setTexture(input, index: 0)
        enc.setTexture(output, index: 1)
        enc.setBytes(&p, length: MemoryLayout<Params>.stride, index: 0)

        let tgW = min(pipeline.threadExecutionWidth, 16)
        let tgH = max(1, min(pipeline.maxTotalThreadsPerThreadgroup / tgW, 16))
        let threadsPerGroup = MTLSize(width: tgW, height: tgH, depth: 1)
        let grid = MTLSize(width: output.width, height: output.height, depth: 1)
        enc.dispatchThreads(grid, threadsPerThreadgroup: threadsPerGroup)
        enc.endEncoding()
        cmd.commit()
        cmd.waitUntilCompleted()
    }

    public func renderToCGImage(_ image: CIImage, extent: CGRect? = nil) -> CGImage? {
        let rect = extent ?? image.extent
        guard rect.width > 0, rect.height > 0, rect.width.isFinite, rect.height.isFinite else {
            return nil
        }
        return ciContext.createCGImage(image, from: rect, format: .RGBA8, colorSpace: colourSpace)
    }

    public func renderToRGBA8(_ image: CIImage, extent: CGRect? = nil) -> (bytes: [UInt8], width: Int, height: Int)? {
        let rect = (extent ?? image.extent).integral
        let w = Int(rect.width)
        let h = Int(rect.height)
        guard w > 0, h > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        bytes.withUnsafeMutableBytes { ptr in
            guard let base = ptr.baseAddress else { return }
            ciContext.render(
                image,
                toBitmap: base,
                rowBytes: w * 4,
                bounds: rect,
                format: .RGBA8,
                colorSpace: colourSpace
            )
        }
        return (bytes, w, h)
    }

    public func makeCIImage(from pixelBuffer: CVPixelBuffer) -> CIImage {
        CIImage(cvPixelBuffer: pixelBuffer)
    }
}
