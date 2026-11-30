import Testing

/// Serializes every suite that toggles the process-wide `PrivateAPIPolicy.isEnabled` flag or needs it on (the blur
/// backdrop's, macOS; the luma's, both platforms), so that none sees `isEnabled == false` while another checks the
/// private path. The luma's suite ran beside the others and failed them on CI (2026-11-28).
@MainActor @Suite("Blur backdrop", .serialized) enum BlurBackdropSuite {}
