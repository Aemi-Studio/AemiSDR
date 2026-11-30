import Obfuscation

extension _InternedKeys {
    /// iOS's `CAFilter` has no `-inputKeys`; this names a key's type, nil for a key the filter does not have (probed).
    @Obfuscated static var keyTypeSelector = "CAMLTypeForKey:"
    /// The HDR range brought into SDR before a blur, as the system's materials do (diary 2026-11-28-01).
    @Obfuscated static var dynamicRangeFilterID = "sdrNormalize"
    /// The identity filter a luma backdrop needs to be rendered, and so read (ADR-0010).
    @Obfuscated static var identityFilterID = "colorMatrix"
    @Obfuscated static var lumaChangeSelector = "backdropLayer:didChangeLuma:"

    /// The luma backdrop's flags (`(Bool) -> Void` setters); `windowServerAware` is macOS's only (absent on iOS 27.2).
    enum LumaFlag {
        @Obfuscated static var tracks = "setTracksLuma:"
        @Obfuscated static var enabled = "setEnabled:"
        @Obfuscated static var filtered = "setAllowsFilteredLuma:"
        @Obfuscated static var windowServerAware = "setWindowServerAware:"
    }

    /// The luma backdrop's values: seconds between readings (`Double`), the part read (`CGRect`).
    enum LumaValue {
        @Obfuscated static var interval = "setLumaUpdateRate:"
        @Obfuscated static var region = "setLumaSubrect:"
    }
}
