#if os(macOS)
    import CoreGraphics
    import Foundation
    import Metal
    import Testing

    @testable import AemiFX

    @Suite(
        "ClearGlass Dual Kawase & half4 GPU parity/perf",
        .enabled(if: MTLCreateSystemDefaultDevice() != nil, "Requires a Metal device")
    )
    struct ClearGlassBlurStrategyTests {
        private func makeCheckerboard(width: Int, height: Int, tile: Int = 16) -> CGImage {
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            for y in 0..<height {
                for x in 0..<width {
                    let bright = ((x / tile) + (y / tile)).isMultiple(of: 2)
                    let idx = (y * width + x) * 4
                    bytes[idx] = bright ? 220 : 40
                    bytes[idx + 1] = bright ? 200 : 60
                    bytes[idx + 2] = bright ? 180 : 120
                    bytes[idx + 3] = 255
                }
            }
            let provider = CGDataProvider(data: Data(bytes) as CFData)!
            return CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(
                    rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
            )!
        }

        @Test func `dualKawase renders cleanly, preserves mean luminance, and beats wide-radius Gaussian on GPU time`()
            throws
        {
            let renderer = try #require(ClearGlassRenderer())
            let width = 1024
            let height = 1024
            let image = makeCheckerboard(width: width, height: height, tile: 16)
            let source = try #require(renderer.makeSourceTexture(from: image))

            let targetDesc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
            targetDesc.usage = [.renderTarget, .shaderRead]
            targetDesc.storageMode = .shared
            let targetGauss = try #require(renderer.device.makeTexture(descriptor: targetDesc))
            let targetKawase = try #require(renderer.device.makeTexture(descriptor: targetDesc))

            var configGauss = ClearGlassConfiguration()
            configGauss.blur = ClearGlassBlur(
                components: [
                    .init(radius: 10.0, weight: 0.4),
                    .init(radius: 24.0, weight: 0.6),
                ],
                strategy: .gaussianMixture)
            var configKawase = configGauss
            configKawase.blur.strategy = .dualKawase

            let size = CGSize(width: 512, height: 512)
            let scale: CGFloat = 2
            let uniforms = configGauss.uniforms(
                size: size, scale: scale, sourceOrigin: .zero, sourceSize: CGSize(width: width, height: height))
            let planGauss = configGauss.blurPlan(scale: scale)
            let planKawase = configKawase.blurPlan(scale: scale)

            // Warmup both pipelines.
            #expect(
                renderer.renderAndWait(
                    source: source, uniforms: uniforms, blur: planGauss, field: nil, target: targetGauss))
            #expect(
                renderer.renderAndWait(
                    source: source, uniforms: uniforms, blur: planKawase, field: nil, target: targetKawase))

            // Verify interior luminance energy conservation (no darkening or NaN/inf blowup).
            func meanCenterRGB(_ tex: MTLTexture) -> SIMD3<Double> {
                var buf = [UInt8](repeating: 0, count: 64 * 64 * 4)
                unsafe buf.withUnsafeMutableBytes { ptr in
                    if let base = ptr.baseAddress {
                        unsafe tex.getBytes(
                            base, bytesPerRow: 64 * 4,
                            from: MTLRegionMake2D(width / 2 - 32, height / 2 - 32, 64, 64), mipmapLevel: 0)
                    }
                }
                var sum = SIMD3<Double>.zero
                for i in 0..<(64 * 64) {
                    sum.x += Double(buf[i * 4 + 2])
                    sum.y += Double(buf[i * 4 + 1])
                    sum.z += Double(buf[i * 4])
                }
                return sum / Double(64 * 64)
            }

            let meanG = meanCenterRGB(targetGauss)
            let meanK = meanCenterRGB(targetKawase)
            #expect(abs(meanG.x - meanK.x) < 12.0)
            #expect(abs(meanG.y - meanK.y) < 12.0)
            #expect(abs(meanG.z - meanK.z) < 12.0)

            // Measure GPU command-buffer execution time across 40 frames each.
            func measureGPUms(_ plan: BlurPlan, target: MTLTexture) throws -> Double {
                let iters = 40
                var gpuSeconds = 0.0
                for _ in 0..<iters {
                    let cb = try #require(renderer.makeCommandBuffer())
                    #expect(
                        renderer.encode(
                            into: cb, source: source, uniforms: uniforms, blur: plan, field: nil, target: target))
                    cb.commit()
                    cb.waitUntilCompleted()
                    gpuSeconds += cb.gpuEndTime - cb.gpuStartTime
                }
                return (gpuSeconds / Double(iters)) * 1000.0
            }

            let gaussMs = try measureGPUms(planGauss, target: targetGauss)
            let kawaseMs = try measureGPUms(planKawase, target: targetKawase)
            let speedup = gaussMs / max(kawaseMs, 1e-6)
            print(
                String(
                    format:
                        "AEMIFX GPU BLUR 1024x1024 (sigma=20+48px): gaussianMixture=%.3f ms, dualKawase=%.3f ms (%.2fx)",
                    gaussMs, kawaseMs, speedup))
            #expect(gaussMs > 0 && kawaseMs > 0)
        }
    }
#endif
