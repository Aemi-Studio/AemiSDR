# CI

`.github/workflows/ci.yml` calls the family's pinned swift-ci workflow, configured by `action.json`; run the same
checks locally with `.ci/swift-ci local`.

Each change runs quality (swift-format over the package layout and the analyzers), the macOS debug tests on
Swift 6.4.1 and 6.3.3 (Xcode 26.6), and `swift-ci`'s built-in `platforms` check for the `AemiFX` and `AemiSDR`
schemes targeting the iOS Simulator (using Xcode's toolchain with `SWIFT_SUPPRESS_WARNINGS=NO` and
`CODE_SIGNING_ALLOWED=NO`). MetalToolchain is downloaded before tests and platform builds, and Z3 is installed
before test legs. Release and sanitizer runs are nightly (when a commit landed) or manual.

`baselines/` accepts the findings that predate the analyzers' adoption (deadwood 3, dolly 143); only a new one
fails. They are a recorded backlog, not a claim that the findings are wrong: shrink them by fixing the code.
