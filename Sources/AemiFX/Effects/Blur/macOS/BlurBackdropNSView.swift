#if os(macOS)
    import AppKit

    /// A view that blurs what is under it in its window by a `BlurRecipe` (ADR-0009, roadmap 0020). A recipe given is applied on
    /// the next main-actor turn, never in the one it was given in: SwiftUI gives it during an update, and changing the layer tree
    /// then crashes on macOS 26 (noted in `BackdropBlurView`). Several recipes in one turn are applied once, the last.
    ///
    /// Without the private backdrop (policy off, class missing) it is the system's material, cut by the same mask; with Reduce
    /// Transparency it is the window's background colour.
    public final class BlurBackdropNSView: NSView {
        public var recipe: BlurRecipe? {
            didSet { if recipe != oldValue { schedule() } }
        }
        /// Backdrops with the same group share one capture of what is under them.
        public var groupName: String? {
            didSet { if groupName != oldValue { shareCapture() } }
        }
        /// With no `groupName`, share one capture with every other backdrop of the window that does too, as the system's
        /// materials do (one group a window, probed: `backgroundGroup-%p`): what is under them is captured once a frame,
        /// not once a backdrop. Backdrops that share a capture do not see each other, so only for ones that do not overlap.
        public var sharesWindowCapture = false {
            didSet { if sharesWindowCapture != oldValue { shareCapture() } }
        }
        /// Blurs what is behind the window (the desktop, other windows) rather than what is under it inside the window.
        public var behindWindow = false {
            didSet { if behindWindow != oldValue { schedule(rebuild: true) } }
        }

        private(set) var mode: BlurBackdropMode?
        private var backdrop: BlurBackdropLayer?
        private var material: NSVisualEffectView?
        private var scheduled = false
        private var accessibilityObserver: (any NSObjectProtocol)?

        /// Test seam: the backdrop's filter assignments.
        var filterAssignmentCount: Int { backdrop?.filterAssignmentCount ?? 0 }

        override public init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            accessibilityObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.schedule(rebuild: true) }
            }
        }

        @available(*, unavailable)
        public required init?(coder: NSCoder) { nil }

        isolated deinit {
            if let accessibilityObserver { NSWorkspace.shared.notificationCenter.removeObserver(accessibilityObserver) }
        }

        override public func hitTest(_ point: NSPoint) -> NSView? { nil }

        override public func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            shareCapture()
        }

        /// The capture's group: the one named, the window's when it shares the window's, else its own.
        var captureGroup: String? {
            if let groupName { return groupName }
            // `window` is AppKit's unowned(unsafe) reference: read once, on the main actor, while the view is in it.
            guard sharesWindowCapture, let window = unsafe window else { return nil }
            return "AemiSDR.window.\(window.windowNumber)"
        }

        private func shareCapture() {
            if let group = captureGroup { backdrop?.share(group) }
        }

        override public func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let resized = backdrop?.layer.frame.size != bounds.size
            backdrop?.layer.frame = bounds
            // A masked filter is fitted to the layer's size when it is assigned: a new size needs the filters again.
            if resized, !bounds.isEmpty { backdrop?.refit() }
            CATransaction.commit()
            material?.frame = bounds
        }

        private var rebuildPending = false
        /// Test hook: when non-nil, overrides `NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency`
        /// so tests are deterministic on headless CI runners where Reduce Transparency may be enabled.
        var reduceTransparencyOverride: Bool?

        private func schedule(rebuild: Bool = false) {
            rebuildPending = rebuildPending || rebuild
            guard !scheduled else { return }
            scheduled = true
            Task { @MainActor [weak self] in self?.applyPending() }
        }

        /// Applies the latest recipe now. Called on the turn after it was given (and by tests).
        func applyPending() {
            scheduled = false
            let reduce = reduceTransparencyOverride ?? NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
            if rebuildPending || mode == nil || (mode == .opaque) != reduce {
                rebuild(reduceTransparency: reduce)
            }
            rebuildPending = false
            guard let recipe else { return }
            switch mode {
            case .backdrop:
                if backdrop?.apply(recipe) == false {
                    backdrop?.layer.removeFromSuperlayer()
                    backdrop = nil
                    installMaterial(for: recipe)
                }
            case .material: installMaterial(for: recipe)
            case .opaque, nil: break
            }
        }

        private func rebuild(reduceTransparency: Bool) {
            backdrop?.layer.removeFromSuperlayer()
            backdrop = nil
            material?.removeFromSuperview()
            material = nil
            layer?.backgroundColor = nil
            let made =
                reduceTransparency ? nil : BlurBackdropLayer.make(groupName: captureGroup, behindWindow: behindWindow)
            mode = BlurBackdropMode.choose(reduceTransparency: reduceTransparency, backdropAvailable: made != nil)
            switch mode {
            case .backdrop:
                guard let made else { return }
                made.layer.frame = bounds
                layer?.addSublayer(made.layer)
                backdrop = made
            case .opaque: layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
            case .material, nil: break
            }
        }

        /// The system's material in the backdrop's place, within the window, cut by the recipe's mask so that a variable blur's
        /// fallback fades too.
        private func installMaterial(for recipe: BlurRecipe) {
            let view = material ?? NSVisualEffectView(frame: bounds)
            view.blendingMode = behindWindow ? .behindWindow : .withinWindow
            view.material = behindWindow ? .underWindowBackground : .headerView
            view.state = .followsWindowActiveState
            if case .variable(let mask) = recipe.shape, let image = BlurMaskImages.image(for: mask) {
                view.maskImage = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
            } else {
                view.maskImage = nil
            }
            if material == nil {
                view.autoresizingMask = [.width, .height]
                addSubview(view)
                material = view
            }
        }
    }
#endif
