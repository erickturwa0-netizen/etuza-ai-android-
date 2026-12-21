# ETUZA AI SMS Assistant

Status: implementation in progress. This document records the approved scope and release gates.

## User-approved behavior
- SMS Assistant is part of ETUZA AI, not a separate app.
- The user may choose ETUZA AI as Android's default SMS app through the Android system role prompt.
- Once enabled, automatic AI replies may be sent to ordinary person-to-person contacts without a per-message confirmation.
- Do not reply to OTP/verification messages, bank/payment/security alerts, promotional/marketing messages, short codes, opt-out instructions, suspected spam, or messages whose classification is uncertain.
- Preserve the existing Flutter chat, Rust networking/AI core, Supabase anonymous sign-in, model selector, and multi-ABI release workflow.

## Safety and privacy requirements
- Never silently replace the current default SMS app. Explain the consequences and invoke the Android system role request only after the user taps Enable.
- The app must remain a functional SMS app before it asks the user to become the default handler. Implement incoming delivery, conversation storage/display, compose/send, and reply handling first.
- Automatic replies are off until the user explicitly enables them. Provide global pause, per-sender block/allow controls, and a visible sent-reply history.
- Process only the incoming message and the minimum recent thread context needed for a reply. Do not upload the inbox or unrelated conversations.
- Disclose that message text/context is sent to the configured ETUZA AI gateway for reply generation.
- Use a conservative local classifier; uncertain means no reply. Never send replies to OTPs, finance/security alerts, promotions, short codes, spam, or STOP/unsubscribe requests.
- Prevent duplicate replies, SMS reply loops, and concurrent duplicate processing. Persist message/reply state locally.
- If the AI gateway, Supabase session, or network is unavailable, keep normal SMS receive/send working and do not send a guessed reply.
- Do not log message bodies, access tokens, or phone numbers in diagnostic logs.

## Implementation stages
1. Add and test the local conservative SMS safety classifier.
2. Implement the native Android SMS role contract and local SMS conversation store. Verify Android 10 through Android 15 role eligibility and incoming/outgoing flows.
3. Add a Flutter SMS inbox, conversation screen, compose flow, and settings. Do not expose the role request until stage 2 is complete.
4. Integrate background AI replies using a short-lived authenticated session credential stored securely; do not persist a long-lived access token in plain preferences.
5. Add deduplication, reply-loop prevention, opt-out controls, audit history, and failure handling.
6. Run static analysis, unit/instrumentation tests, and CI builds for ARMv7, ARM64, and x86_64. Test on a real Android 15 device before publishing an APK.

## Release gate
A release must not request or accept the default SMS role until the app can reliably receive, display, store, and send SMS independently of the AI feature. No APK should be described as complete until CI and device tests pass.
