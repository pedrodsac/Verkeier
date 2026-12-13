# ValhallaMobile (local copy)

This package is a copy of [Rallista/valhalla-mobile](https://github.com/Rallista/valhalla-mobile)
at tag `0.6.3` (revision `b47ad5a9aa5d907df329bd2a0bfcc9080220c9d8`), used for on-device
walking routes. It is MIT licensed; see `LICENSE.md`.

## Why it is vendored

The upstream repository has a git submodule, `src/valhalla`, that points at the full
Valhalla C++ repository. The package doesn't need it, because it links a prebuilt
`valhalla-wrapper.xcframework` downloaded from the release by URL and checksum.
SwiftPM always clones submodules recursively, though, so every fresh package resolution
(new DerivedData, a reset package cache, CI) spent minutes cloning Valhalla.

This copy contains only what the app needs:

- `Sources/Valhalla` and `Sources/ValhallaObjc`, unchanged from upstream (the DocC
  catalog is left out), except that `ValhallaWrapper.mm` silences `-Wshorten-64-to-32`
  around its import of the Valhalla headers.
- The same binary target URL and checksum.
- The same dependencies, minus `swift-docc-plugin`. Tests and test data are left out.

## Updating

1. Pick the new upstream tag and read its `Package.swift`.
2. Replace `Sources/` with the tag's `apple/Sources/` (leave out `Valhalla.docc`),
   then reapply the pragmas in `ValhallaWrapper.mm`.
3. Update `version`, `binaryChecksum` and the dependency requirements in `Package.swift`.
4. Update the tag and revision in this README.
