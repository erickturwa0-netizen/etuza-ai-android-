# ETUZA AI Android

Standalone Flutter Android chat app with a Rust networking core. It connects to the ETUZA TUNNEL PLUS hosted AI gateway and uses a silent Supabase anonymous session; there is no login or signup screen.

## Architecture
- Flutter: chat UI and model selector.
- Rust: HTTPS POST client for the ETUZA AI gateway.
- Supabase Auth: anonymous session created automatically.
- Gateway: https://etuza-tunnel-plus-web-etuzakis-projects.vercel.app/api/ai-chat

## Supabase setup
Enable Authentication > Sign In / Providers > Allow anonymous sign-ins for project vfdiuratrukfsubwldaq. Anonymous sessions are device-local and cannot be recovered after app data is cleared or the app is reinstalled.

## Build
GitHub Actions builds APKs for ARMv7, ARM64 and x86_64.

## Browser Agent engine

The ETUZA Browser Agent is being extended with an embedded Obscura Rust engine. The intended setup does not require a VPS or remote browser host: Obscura runs inside the Android app and uses the phone's currently active Wi-Fi/mobile-data connection.

- Obscura is the preferred headless engine for Browser Agent navigation, DOM reading and supported actions on compatible Android ARM64 devices.
- The existing Flutter WebView remains available as the visible browser and fallback when the native engine is missing or fails.
- Browser storage is kept inside the app's private storage. A WebView login session is not automatically shared with Obscura.
- The initial native port is experimental and ARM64-only. Other CPU architectures and unsupported Android versions use the WebView fallback.
- Do not assume complete website compatibility. The native engine must pass its Android build workflow and physical-device tests before it is treated as production-ready.

See [Obscura Android build notes](docs/obscura-android.md) and [the experimental ARM64 build workflow](.github/workflows/obscura-android.yml).
