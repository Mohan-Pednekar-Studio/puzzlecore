# Android engine adoption

The preferred feasibility experiment is to compile the same neutral Swift
mechanics sources for Android, rather than maintaining another implementation
of seeded generation, validation and difficulty proof. Keep Android's UI native
(Java/Kotlin), iOS's UI native (SwiftUI), and all game-specific catalogs and
entitlements outside the shared mechanical package.

[Swift 6.3 introduced the official Android SDK](https://www.swift.org/blog/swift-6.3-released/).
The [official Android introduction](https://www.swift.org/documentation/articles/swift-sdk-for-android-getting-started.html)
documents native shared libraries, and [Swift Java's JNI mode](https://docs.swift.org/main/documentation/swiftjavadocumentation/featuresoverview/)
supports Android. Linux compilation on Swift 6.0 remains compatible with the
current package; Android cross-compilation needs a separately pinned supported
Swift SDK, NDK and Java/Gradle toolchain. Follow the matching release's official
[Android build](https://docs.swift.org/main/documentation/swiftandroid/buildingforandroid/)
and [Android test](https://docs.swift.org/latest/documentation/swiftandroid/testing/) guidance.
No Android compilation, bridge, or release is implied by the Linux probe.

## Minimal feasibility milestone

1. Compile the exact reviewed mechanics target into an Android library using
   compatible pinned ARM64 and emulator x86_64 toolchains on Linux.
2. Expose a small versioned JNI interface for generation and deterministic
   validation, using bounded inputs and explicit errors. Keep raw seed bits and
   identifiers stable (unsigned 64-bit seeds must not go through floating point).
   No profile, permission, commerce, service, account, cloud or rank code.
3. Run the same published deterministic fixtures on Linux, iOS and Android for
   V1 and calibrated recipes: complete board identities, givens, solution,
   layout, cage constraints, and evidence. Test malformed boundaries and native
   lifetime handling. No hidden UI interaction or provider state is needed.
4. Embed only a tested AAR/native library in each independent Android app; each
   app pins its engine commit and chooses its own approved families, labels,
   rules copy and resources. Confirm package size, startup, memory, responsive
   offline generation and release-mode shrinker behavior on a real phone.

Use a matching Swift/NDK SDK from official sources; do not add dependencies to
Apple builds or require a Mac runner to validate Android. If native Swift on
Android fails size or reliability constraints, evaluate an existing Android
mechanics implementation against exact deterministic fixtures before choosing
an alternative. Do not silently duplicate the rules or change seeded results.
