import Abysm
import QuartzCore

/// A `CABackdropLayer` (QuartzCore, private) that blurs what is under it in its window by a `BlurRecipe` (ADR-0009). Made through
/// Abysm; `-setScale:` is checked to take a double (probed `v24@0:8d16`) and `-setGroupName:` an object. Applying a recipe equal to
/// the last one does nothing; a different one replaces the filter list once.
@MainActor
final class BlurBackdropLayer {
    let layer: CALayer
    private let setScale: (CALayer, Double) throws(RuntimeError) -> Void
    private(set) var applied: BlurRecipe?
    /// Test seam: how many times the filter list was assigned.
    private(set) var filterAssignmentCount = 0

    private let setGroupName: (CALayer, String) throws(RuntimeError) -> Void

    private init(
        layer: CALayer,
        setScale: @escaping (CALayer, Double) throws(RuntimeError) -> Void,
        setGroupName: @escaping (CALayer, String) throws(RuntimeError) -> Void
    ) {
        self.layer = layer
        self.setScale = setScale
        self.setGroupName = setGroupName
    }

    /// Names the capture this layer shares: backdrops with the same name in a window capture what is under them once.
    func share(_ groupName: String) {
        try? setGroupName(layer, groupName)
    }

    /// A backdrop layer, or nil when private API is off or the class or its setters do not resolve. Layers with the same
    /// `groupName` share one capture of what is under them. `behindWindow` (macOS): it blurs what is behind the window (the
    /// desktop, other windows) rather than what is under it inside it.
    static func make(groupName: String? = nil, behindWindow: Bool = false) -> BlurBackdropLayer? {
        guard let backdrop = BackdropLayerClass() else {
            _PrivateAPIDiagnostics.logOnce(
                key: "blurBackdropLayer", "CABackdropLayer unavailable; blur falls back to the material.")
            return nil
        }
        let layer = backdrop.type.init()
        if let groupName { try? backdrop.setGroupName(layer, groupName) }
        // macOS only (iOS's layer has no such method); off, it samples only the window's own layers.
        try? backdrop.flag(_InternedKeys.LumaFlag.windowServerAware)?(layer, behindWindow)
        return BlurBackdropLayer(layer: layer, setScale: backdrop.setScale, setGroupName: backdrop.setGroupName)
    }

    /// Installs the recipe's filters; false when they could not be made (the caller falls back). Equal recipes do no work.
    @discardableResult
    func apply(_ recipe: BlurRecipe) -> Bool {
        if recipe == applied { return true }
        guard let filters = BlurFilterFactory.filters(for: recipe) else { return false }
        if recipe.captureScale.isFinite, recipe.captureScale > 0, recipe.captureScale != applied?.captureScale {
            try? setScale(layer, recipe.captureScale)
        }
        layer.filters = filters
        filterAssignmentCount += 1
        applied = recipe
        return true
    }

    /// Assigns the applied recipe's filters again, for a layer that changed size: the variable blur's mask is fitted to the layer
    /// when the filters are assigned, so a mask set while the layer was empty (a SwiftUI view before its first layout) stays
    /// unfitted and the blur ends at the layer's edge at full strength. Plain blurs need nothing.
    func refit() {
        guard let applied, case .variable = applied.shape, let filters = BlurFilterFactory.filters(for: applied) else {
            return
        }
        layer.filters = filters
        filterAssignmentCount += 1
    }
}
