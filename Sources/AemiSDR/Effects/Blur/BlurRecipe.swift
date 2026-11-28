import Foundation

/// A blur, as a value (ADR-0009): its shape (uniform, or variable under a mask), its radius, and the colour filters that follow it.
public struct BlurRecipe: Sendable, Equatable {
    public enum Shape: Sendable, Equatable {
        case uniform
        case variable(BlurMask)
    }

    public var shape: Shape
    /// The blur radius in points; zero, negative or not finite: no blur.
    public var radius: Double
    /// `colorSaturate`'s amount after the blur; 1 leaves colour as it is.
    public var saturation: Double = 1
    /// `colorBrightness`'s amount after the blur; 0 leaves brightness as it is.
    public var brightness: Double = 0
    /// Brings what is under it into the standard range before blurring, as the system's materials do (probed, macOS 27.2:
    /// `sdrNormalize` first): an HDR highlight (a video, a sun drawn past white) is not spread into a glow by the blur.
    public var normalizesDynamicRange = true
    /// Smooths the blur's edges where it meets unblurred content.
    public var normalizesEdges = true
    /// The resolution the backdrop is captured at, relative to the screen's; below 1 is cheaper and softer.
    public var captureScale: Double = 1

    public init(shape: Shape, radius: Double) {
        self.shape = shape
        self.radius = radius
    }

    /// The capture scale the system's materials use for a radius this large (probed, macOS 27.2: radius 30 at 0.125, about four
    /// points of blur a captured pixel): full for small radii, where a coarser capture shows, down to an eighth. A blur
    /// this wide hides the coarser capture; it costs a fraction of the pixels.
    public static func adaptiveCaptureScale(radius: Double) -> Double {
        guard radius.isFinite, radius > 8 else { return 1 }
        return min(1, max(0.125, 4 / radius))
    }

    /// The same, captured at `adaptiveCaptureScale(radius:)`.
    public func capturedAdaptively() -> Self {
        var recipe = self
        recipe.captureScale = Self.adaptiveCaptureScale(radius: radius)
        return recipe
    }

    public static func uniform(radius: Double) -> Self { Self(shape: .uniform, radius: radius) }
    public static func variable(radius: Double, mask: BlurMask) -> Self { Self(shape: .variable(mask), radius: radius) }
}
