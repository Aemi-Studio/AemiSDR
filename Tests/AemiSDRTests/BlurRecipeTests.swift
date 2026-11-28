import CoreGraphics
import Testing

@testable import AemiSDR

/// Roadmap 0020 slice 1: what a blur is, as values, and the filters it asks for, without touching private API.
@Suite("Blur recipe and plan") struct BlurRecipeTests {
    @Test func `an edge mask is the solid part's fraction of the layer, clamped`() {
        #expect(BlurMask.edge(.top, solid: 38, fade: 38).solidFraction == 0.5)
        #expect(BlurMask.edge(.bottom, solid: 0, fade: 24).solidFraction == 0)
        #expect(BlurMask.edge(.top, solid: 10, fade: 0).solidFraction == 1)
        #expect(BlurMask.edge(.top, solid: -5, fade: -5).solidFraction == 1)
    }

    @Test func `a uniform recipe plans a gaussian blur and no colour filter`() {
        let plan = BlurFilterPlan.filters(for: .uniform(radius: 20))
        #expect(plan.map(\.type) == ["sdrNormalize", "gaussianBlur"])
        #expect(plan.last?.values.contains(.number("inputRadius", 20)) == true)
    }

    @Test func `a variable recipe plans a masked blur carrying its mask and normalised edges`() {
        let mask = BlurMask.edge(.top, solid: 38, fade: 38)
        let plan = BlurFilterPlan.filters(for: .variable(radius: 24, mask: mask))
        #expect(plan.map(\.type) == ["sdrNormalize", "variableBlur"])
        let values = plan.last?.values ?? []
        #expect(values.contains(.number("inputRadius", 24)) && values.contains(.mask("inputMaskImage", mask)))
        #expect(values.contains(.flag("inputNormalizeEdges", true)))
    }

    @Test func `saturation and brightness follow the blur, in that order, only when they change something`() {
        var recipe = BlurRecipe.uniform(radius: 12)
        recipe.saturation = 1.8
        recipe.brightness = -0.08
        #expect(
            BlurFilterPlan.filters(for: recipe).map(\.type)
                == ["sdrNormalize", "gaussianBlur", "colorSaturate", "colorBrightness"])
        recipe.saturation = 1
        #expect(BlurFilterPlan.filters(for: recipe).map(\.type) == ["sdrNormalize", "gaussianBlur", "colorBrightness"])
    }

    @Test func `the dynamic range is brought into the standard one before the blur, as the system's materials do`() {
        var recipe = BlurRecipe.uniform(radius: 12)
        #expect(BlurFilterPlan.filters(for: recipe).first == BlurFilterSpec(type: "sdrNormalize", values: []))
        recipe.normalizesDynamicRange = false
        #expect(BlurFilterPlan.filters(for: recipe).map(\.type) == ["gaussianBlur"])
    }

    @Test func `a radius of zero or less, or not finite, plans no blur`() {
        #expect(BlurFilterPlan.filters(for: .uniform(radius: 0)).isEmpty)
        #expect(BlurFilterPlan.filters(for: .uniform(radius: .nan)).isEmpty)
        #expect(BlurFilterPlan.filters(for: .variable(radius: -1, mask: .edge(.top, solid: 1, fade: 1))).isEmpty)
    }

    @Test func `a wide blur is captured coarser, as the system's materials: full up to 8, an eighth from 32`() {
        #expect(BlurRecipe.adaptiveCaptureScale(radius: 4) == 1)
        #expect(BlurRecipe.adaptiveCaptureScale(radius: 8) == 1)
        #expect(BlurRecipe.adaptiveCaptureScale(radius: 16) == 0.25)
        #expect(BlurRecipe.adaptiveCaptureScale(radius: 30) == 4.0 / 30)
        #expect(BlurRecipe.adaptiveCaptureScale(radius: 100) == 0.125)
        #expect(BlurRecipe.adaptiveCaptureScale(radius: .nan) == 1)
        #expect(BlurRecipe.uniform(radius: 40).capturedAdaptively().captureScale == 0.125)
    }
}
