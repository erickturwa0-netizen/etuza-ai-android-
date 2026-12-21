# ETUZA AI WhatsApp Group Agent

Status: foundation scaffold; mock-only. No WhatsApp account is linked and no messages or group settings are changed.

## Requested group controls

- Remove a participant (subject to admin rights; removal is not a permanent platform-wide ban).
- Change group name and description.
- Restrict sending messages to admins, then restore all-participant messaging.
- Restrict group-info edits to admins, then restore participant editing where supported.
- Detect and log participant join and leave events, including who joined/left and the group identifier.
- Read group metadata and participant/admin roles; audit proposed and completed actions.

## Join/leave event monitoring

The event normalizer in `src/group-events.mjs` accepts mock participant-update events and emits normalized `member_joined` / `member_left` records. It handles multiple participants in one event and ignores unsupported event types or incomplete records. A future Baileys adapter must translate the actual library event payload into this normalized shape; the live adapter is not connected yet.

Join/leave detection can be automatic. Notifications or welcome/goodbye messages should be separately configurable; automatic public replies are off by default to avoid unwanted messages. Historical membership changes before the account is linked cannot be reconstructed reliably.

## Safety and execution policy

The selected transport is Baileys for an existing WhatsApp account. Baileys is an unofficial WhatsApp Web protocol client, not an official Meta API. It can break when WhatsApp changes its protocol and may expose the account to restrictions. Do not describe this automation as officially authorized by Meta.

The first release runs in mock mode only. Internal event classification and logging may run automatically. Externally visible or consequential group actions (participant removal, name/description change, announcement-only mode, permission changes) require explicit owner approval before an adapter executes them. No bulk unsolicited messaging.

The linked account must be a group admin for admin-only operations. Actual support depends on WhatsApp's current protocol and the account's privileges. Prior group history is not guaranteed to be available. Message plaintext is visible to the linked-device service after decryption; minimize retention and protect access.

## Architecture

1. Flutter dashboard: Groups, Agent Rules, Pending Approvals, Commands, Audit Logs, Emergency Stop.
2. Separate Node.js service; Baileys transport isolated from Android.
3. LangGraph workflow: event intake -> context lookup -> policy evaluation -> proposed action -> owner approval -> adapter execution -> audit record.
4. Supabase persistence for allowlists, rules, approvals and audit events. Never commit QR codes, pairing secrets or session credentials.
5. Encrypted session storage on the host.

## Command mapping

| Command | Operation | Default |
|---|---|---|
| ban/remove member | remove participant | approval required |
| change group name | update subject | approval required |
| change description | update description | approval required |
| lock group | admins-only messaging | approval required |
| unlock group | all-participant messaging | approval required |
| admins only edit info | restrict group-info edits | approval required |
| members can edit info | restore participant edits | approval required |

## Local mock tests

Run `npm test` from `server/whatsapp-agent`. Tests cover policy decisions and normalized membership events; they do not connect to WhatsApp or mutate a real group.

## Not yet implemented

No QR/pairing flow, Baileys socket, live group mutation, deployment or APK release. LangGraph orchestration and Supabase persistence remain later integration steps.
