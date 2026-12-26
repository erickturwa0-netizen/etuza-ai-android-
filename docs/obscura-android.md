# Obscura Android build notes

ETUZA AI is experimenting with embedding the upstream Obscura Rust browser library inside the Android application. The intended runtime does not need a VPS or remote browser service: navigation and page processing use the network connection currently available to the user's phone.

## Current plan

- Obscura Rust is the preferred Browser Agent engine on supported Android ARM64 devices.
- The existing Android WebView remains the visible browser and fallback when Obscura cannot load, cannot navigate a page, or the device ABI/runtime is unsupported.
- The browser state, cookies, and storage are local to the app.
- Network requests use Android's app networking permission and active Wi-Fi/mobile-data connection.
- The existing DOM action safeguards remain in place. Passwords, payment, submission, deletion, and other high-impact actions must not be silently executed.

## Android support caveat

Upstream Obscura does not publish an official Android APK/library binary. This integration uses an experimental third-party Android/Bionic ARM64 port based on a pinned Obscura v0.2.6 source revision. Its reported smoke tests are limited; full browser compatibility, WebView parity, and reliability across Android devices are not established. The accompanying V8 archive is a third-party prebuilt artifact. It is checksum-pinned in CI, but its provenance has not been independently audited.

The initial native build is therefore ARM64-only and intended for API 28+ devices. ARMv7, x86_64, and older Android devices continue to use the WebView fallback. No APK should be advertised as having a working native Obscura engine until the Android build workflow passes and the engine is tested on physical devices.

## Build

Run the experimental workflow `.github/workflows/obscura-android.yml` to build the native ARM64 library. The normal ETUZA AI APK release pipeline should package the library only after this workflow is green. Do not remove the existing `etuza_ai_core` Rust networking library or the WebView browser.
