// Deprecated compatibility shim re-exporting AemiFX.
// Breaking-change deadline: 2027-05-30. Migrate `import AemiSDR` to `import AemiFX`.

@_exported public import AemiFX

@available(
    *,
    deprecated,
    message: "Import AemiFX instead of AemiSDR. The AemiSDR compatibility product will be removed after 2027-05-30."
)
public enum AemiSDRDeprecationNotice {}
