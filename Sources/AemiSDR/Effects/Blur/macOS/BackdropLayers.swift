#if os(macOS)
    import AppKit
    import Abysm

    /// The backdrop layers AppKit and SwiftUI make for their materials and glass (`NSVisualEffectView`, `NSGlassEffectView`,
    /// SwiftUI's own): in a window that is not opaque they sample what is behind the window (`windowServerAware`), so a
    /// floating surface inside it shows the desktop rather than the content under it. `keepWithinWindow(in:)` turns that off
    /// for every one under a layer.
    @MainActor
    public enum BackdropLayers {
        /// Makes every backdrop layer under `root` (itself included) sample only the window's own layers. A no-op when private
        /// API is off or the class does not resolve.
        public static func keepWithinWindow(in root: CALayer) {
            guard let backdrop = BackdropLayerClass(),
                let behind = backdrop.flag(_InternedKeys.LumaFlag.windowServerAware)
            else { return }
            func walk(_ layer: CALayer) {
                if layer.isKind(of: backdrop.type),
                    (layer.value(forKey: _InternedKeys.samplesBehindWindowKey) as? Bool) != false
                {
                    try? behind(layer, false)
                }
                for sub in layer.sublayers ?? [] { walk(sub) }
            }
            walk(root)
        }
    }
#endif
