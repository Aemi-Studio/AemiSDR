//
//  _InternedKeys.swift
//  AemiSDR
//

import Obfuscation

/// Centralized storage for interned string keys used across the framework.
///
/// This enum uses the InternedStrings framework to efficiently manage string keys
/// for runtime operations. By centralizing these keys, we:
/// - Reduce string duplication across the codebase
/// - Provide compile-time safety for key references
/// - Enable efficient string comparison via pointer equality
package enum _InternedKeys {
    // MARK: - Filter Identifiers

    @Obfuscated static var caLayerFilterClass = "CAFilter"
    @Obfuscated static var filterCreationSelector = "filterWithType:"
    @Obfuscated static var blurFilterID = "gaussianBlur"
    @Obfuscated static var compositeFilterID = "sourceOver"
    @Obfuscated static var saturateFilterID = "colorSaturate"
    @Obfuscated static var brightnessFilterID = "colorBrightness"

    // MARK: - Filter Parameters

    @Obfuscated static var radiusParam = "inputRadius"
    @Obfuscated static var normalizeParam = "inputNormalizeEdges"
    @Obfuscated static var maskParam = "inputMaskImage"
    @Obfuscated static var amountParam = "inputAmount"

    // MARK: - Key Paths

    @Obfuscated static var filterListKey = "filters"
    @Obfuscated static var kindKey = "filterType"
    @Obfuscated static var kindFallbackA = "type"
    @Obfuscated static var kindFallbackB = "name"
    @Obfuscated static var scaleFactorKey = "scale"
    @Obfuscated static var tintColorKey = "colorTint"
    @Obfuscated static var tintAlphaKey = "colorTintAlpha"
    @Obfuscated static var radiusValueKey = "blurRadius"
    @Obfuscated static var saturationKey = "saturationDeltaFactor"
    @Obfuscated static var grayLevelKey = "grayscaleTintLevel"
    @Obfuscated static var grayAlphaKey = "grayscaleTintAlpha"
    @Obfuscated static var burnLevelKey = "colorBurnTintLevel"
    @Obfuscated static var burnAlphaKey = "colorBurnTintAlpha"
    @Obfuscated static var darkAlphaKey = "darkeningTintAlpha"
    @Obfuscated static var darkHueKey = "darkeningTintHue"
    @Obfuscated static var darkSatKey = "darkeningTintSaturation"
    @Obfuscated static var zoomKey = "zoom"

    // MARK: - iOS-Only Keys

    @Obfuscated static var maskedBlurFilterID = "variableBlur"

    // MARK: - Backdrop layer (both platforms; roadmap 0020, diary 2026-11-12-01)

    @Obfuscated static var backdropClass = "CABackdropLayer"
    @Obfuscated static var setScaleSelector = "setScale:"
    @Obfuscated static var setGroupNameSelector = "setGroupName:"
    @Obfuscated static var inputKeysSelector = "inputKeys"
    @Obfuscated static var filterTypesSelector = "filterTypes"

    #if os(iOS)

        // Effect View Classes
        @Obfuscated static var customBlurEffectClass = "_UICustomBlurEffect"
        @Obfuscated static var backdropViewClass = "_UIVisualEffectBackdropView"
        @Obfuscated static var overlaySubviewClass = "_UIVisualEffectSubview"

        // Key Paths
        @Obfuscated static var effectsListKey = "viewEffects"
        @Obfuscated static var pendingValuesKey = "requestedValues"
        @Obfuscated static var scaleHintKey = "requestedScaleHint"
        @Obfuscated static var colorKey = "color"

        // Backdrop Settings
        @Obfuscated static var effectSettingsGetter = "effectSettings"
        @Obfuscated static var resolveEffectSelector = "effectForUserInterfaceStyle:"
        @Obfuscated static var grayTintEnabledKey = "usesGrayscaleTintView"
        @Obfuscated static var tintEnabledKey = "usesColorTintView"
        @Obfuscated static var burnTintEnabledKey = "usesColorBurnTintView"

        // Selectors
        @Obfuscated static var applyEffectSelector = "applyRequestedEffectToView:"
        @Obfuscated static var commitFiltersSelector = "applyRequestedFilterEffects"

        // Private UIKit Properties
        @Obfuscated static var screenCornerRadiusKey = "_displayCornerRadius"
        @Obfuscated static var traitCornerRadiusKey = "displayCornerRadius"

        // Display corners, per corner: UIWindowScene -> FBSScene -> UIApplicationSceneSettings ->
        // BSCornerRadiusConfiguration (diary 2026-10-20-02).
        @Obfuscated static var sceneBackingKey = "_FBSScene"
        @Obfuscated static var sceneSettingsKey = "settings"
        @Obfuscated static var cornerConfigurationKey = "cornerRadiusConfiguration"
        @Obfuscated static var cornerTopLeftKey = "topLeft"
        @Obfuscated static var cornerTopRightKey = "topRight"
        @Obfuscated static var cornerBottomLeftKey = "bottomLeft"
        @Obfuscated static var cornerBottomRightKey = "bottomRight"

        // CABackdropLayer (private API — capture composited content behind a view)
        @Obfuscated static var backdropLayerClass = "CABackdropLayer"
        @Obfuscated static var backdropGroupNameKey = "groupName"

        // Legacy keys (removed in iOS 26)
        @Obfuscated static var coreImageFiltersKey = "layerUsesCoreImageFilters"
        @Obfuscated static var windowServerAwareKey = "windowServerAware"

        // iOS 26+ CABackdropLayer keys
        @Obfuscated static var backdropEnabledKey = "enabled"
        @Obfuscated static var backdropCaptureOnlyKey = "captureOnly"
        @Obfuscated static var backdropDisablesOccludedKey = "disablesOccludedBackdropBlurs"
        @Obfuscated static var backdropReducesBitDepthKey = "reducesCaptureBitDepth"
    #endif

    // MARK: - macOS-Only Keys

    #if os(macOS)
        @Obfuscated static var backdropLayerRef = "_backdropLayer"
        @Obfuscated static var backdropLayerClassName = "CABackdropLayer"
        /// Read to leave a layer as it is when it already samples within its window (`BackdropLayers`).
        @Obfuscated static var samplesBehindWindowKey = "windowServerAware"
    #endif
}
