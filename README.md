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
