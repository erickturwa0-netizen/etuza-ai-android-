# ETUZA AI WhatsApp Group Agent

Status: live Linked Device QR and group-management code are implemented in Android + the ETUZA Tunnel Plus web API. It is not yet verified with a real WhatsApp account on a deployed build; first QR pairing, reconnect and real group-action tests are still required.

## Account model

- Uses the owner's existing WhatsApp account via WhatsApp > Linked Devices > Link a Device.
- It is not a WhatsApp Bot number and does not create a second bot participant.
- The link is established by scanning the QR shown in ETUZA AI. Never share that QR or a screenshot of it.
- Android authenticates to the WebSocket using the current ETUZA Admin Supabase session. Backend checks the signed \`app_metadata.role = admin\`.
- WhatsApp auth credentials and Signal keys are serialized with Baileys' BufferJSON mechanism, individually encrypted using AES-256-GCM and stored in the dedicated Supabase tables. Encryption key is the Vercel server-only secret \`WHATSAPP_SECRET_ENCRYPTION_KEY\`.
- A Supabase lease prevents concurrent WebSocket sessions from attempting to use the same linked identity at once.
- Stop connection preserves the linked-device credentials. Unlink removes the WhatsApp Linked Device and clears stored credentials/Signal keys, requiring a new QR scan.

## Group discovery and allowlist

- On connection, ETUZA requests groups the linked account already participates in.
- Groups are read-only until the owner explicitly adds an individual group to the allowlist.
- The server rechecks group metadata and verifies the linked account is a group admin before any admin-level mutation.
- The linked account cannot promote itself. If it is not already a group admin, admin actions are denied.
- ETUZA does not join private groups automatically and does not discover groups the linked identity cannot access.

## Supported group actions

Each operation requires a separate owner confirmation in Android and a server-side \`confirmed: true\` check, allowlist check, group admin check, and Emergency Stop check:
- Add one participant by direct-add only.
- Remove one participant.
- Change group subject/name.
- Change group description.
- Restrict sending messages to admins, or restore all-participant messaging.
- Restrict group-info edits to admins, or restore the supported participant-editing mode.

When WhatsApp returns a privacy-restricted or unauthorized direct-add result, ETUZA records the participant as skipped and returns an error. It never creates or sends a group invitation link as a fallback. Group action result and reason are written to the protected audit table; no message history or participant phone numbers are stored in that audit row.

## Emergency Stop

Emergency Stop is stored in \`whatsapp_linked_devices.emergency_stop\`. When it is ON, the server refuses group actions even if an approval is received. The control is available in the Android Activity tab and app bar.

## Reconnect and hosting limit

ETUZA uses the WebSocket endpoint on the existing \`api/telegram-auth.js\` route so the Vercel project does not add another API function. On Vercel Hobby, a function invocation can last at most 300 seconds. The client schedules a planned reconnect before the limit and restores the encrypted durable auth state. This is not an always-on daemon: when Android closes the app or the phone suspends it, live event monitoring stops until the app reconnects. A continuously running background group agent would need an always-on worker host with secure session storage.

## Unofficial protocol warning

Baileys is an unofficial WhatsApp Web protocol library, not an official Meta API. It may break when WhatsApp changes its protocol, and WhatsApp may restrict accounts for unofficial third-party clients. Do not describe the integration as Meta-authorized. The owner chooses to pair their own account and should be prepared for possible restrictions.

## Privacy and safety rules

- Never reveal, log, commit or return pairing QR data, session strings, Signal keys or encryption secrets.
- Keep group histories out of the database unless a separate user-approved feature explicitly requires them.
- No bulk unsolicited messaging.
- No invitation links as a fallback.
- No admin actions unless the live account's group role is verified as admin.
- Require owner approval for every externally visible group mutation.
- Keep Emergency Stop server-side and persist its state.
- Historical joins/leaves before the account is paired cannot be reconstructed reliably.

## Implementation files

- Android: \`lib/whatsapp_group_agent_page.dart\` and \`lib/connectors_page.dart\`.
- WebSocket/API: \`api/telegram-auth.js\` with \`?mode=whatsapp\`.
- Baileys transport: \`server/whatsapp-agent/src/live-session.mjs\`.
- Policy gate: \`server/whatsapp-agent/src/policy.mjs\`.
- Supabase migrations: \`20261221170000_create_whatsapp_linked_device_auth_and_group_policy.sql\` and \`20261221173000_add_whatsapp_agent_emergency_stop.sql\`.

## Verification still required

- Complete Android GitHub Actions build and download the generated APK artifact/release.
- Latest Vercel deployment is READY; verify the first authenticated WebSocket handshake and QR pairing on a real test phone.
- Pair a real test WhatsApp account by scanning QR.
- Verify stored encrypted credentials survive the planned WebSocket reconnect.
- Verify group listing, allowlist, admin role checks, Emergency Stop, and owner-approved test actions in a non-critical test group.
- Verify direct-add privacy denial is skipped with no invite-link fallback.
- Verify existing Telegram personal account login, dialogs and channel imports continue working after replacing the API route export with the WebSocket-capable server export.
