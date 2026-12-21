# ETUZA AI WhatsApp Group Agent

Status: Flutter demo dashboard + LangGraph policy/approval workflow are scaffolded; still mock-only. No WhatsApp account is linked and no messages or group settings are changed.

## Requested group controls

- Add participants by direct group-add only when WhatsApp accepts the add.
- If WhatsApp reports that a person's privacy settings prevent direct addition, skip that person. **Never generate, fetch, or send an invitation link** as a fallback.
- Record successful additions, privacy-restricted skips, and other failures separately.
- Remove a participant (subject to admin rights; removal is not a permanent platform-wide ban).
- Change group name and description.
- Restrict sending messages to admins, then restore all-participant messaging.
- Restrict group-info edits to admins, then restore participant editing where supported.
- Detect and log participant join and leave events, including who joined/left and the group identifier.
- Select a target group from groups the linked account can access.
- Determine whether the bot identity is already a member, needs an invitation, or needs admin promotion by an existing group admin.
- Read group metadata and participant/admin roles; audit proposed and completed actions.

## Group selection, joining and admin role

The dashboard will list accessible groups and let the owner select a target group. The selection flow must distinguish two account models:

1. **Linking the owner's existing WhatsApp account with QR:** Baileys is a linked device for that same WhatsApp identity. It does not create a second bot participant. If that account already belongs to the selected group, the agent operates as that member and inherits its existing role. If it is not a member, an existing group admin must add/invite that account.
2. **A separate bot WhatsApp account/number:** An existing group admin must add/invite that bot identity. An admin cannot be self-assigned by the bot; a current group admin must promote it. The agent must verify the resulting participant role before enabling admin-only tools.

The agent must never claim it joined a group or became admin until a live adapter confirms the participant list and role. Group discovery is limited to groups available to the linked identity; it cannot arbitrarily enter private groups. The selection/join workflow is currently mock-only.

## Join/leave event monitoring

The event normalizer in `src/group-events.mjs` accepts mock participant-update events and emits normalized `member_joined` / `member_left` records. It handles multiple participants in one event and ignores unsupported event types or incomplete records. A future Baileys adapter must translate the actual library event payload into this normalized shape; the live adapter is not connected yet.

Join/leave detection can be automatic. Notifications or welcome/goodbye messages should be separately configurable; automatic public replies are off by default to avoid unwanted messages. Historical membership changes before the account is linked cannot be reconstructed reliably.

## Privacy-respecting participant addition

`src/group-invite.mjs` is a pure workflow planner and outcome classifier. It supports direct-add attempts only. The future adapter must translate WhatsApp's response into `added`, `privacy_restricted`, or `failed`. A privacy-restricted result is recorded as skipped; no invite link is created or sent. The module does not try to infer privacy state before WhatsApp responds, and it has no live transport yet.

## Safety and execution policy

The selected transport is Baileys for an existing WhatsApp account. Baileys is an unofficial WhatsApp Web protocol client, not an official Meta API. It can break when WhatsApp changes its protocol and may expose the account to restrictions. Do not describe this automation as officially authorized by Meta.

The first release runs in mock mode only. Internal event classification and logging may run automatically. Externally visible or consequential group actions (participant addition/removal, name/description change, announcement-only mode, permission changes, joining a group, or requesting admin promotion) require explicit owner approval before an adapter executes them. No bulk unsolicited messaging.

The linked account must be a group admin for admin-only operations. Actual support depends on WhatsApp's current protocol and the account's privileges. Prior group history is not guaranteed to be available. Message plaintext is visible to the linked-device service after decryption; minimize retention and protect access.

## Architecture

1. Flutter dashboard: Groups, Agent Rules, Pending Approvals, Commands, Audit Logs, Emergency Stop.
2. Separate Node.js service; Baileys transport isolated from Android.
3. LangGraph workflow (`src/graph.mjs`): policy evaluation -> interrupt for owner approval -> safe terminal status. Approved requests stop at `approved_transport_not_connected` until a reviewed live transport is implemented.
4. Supabase persistence for allowlists, rules, approvals and audit events. Never commit QR codes, pairing secrets or session credentials.
5. Encrypted session storage on the host.

## Command mapping

| Command | Operation | Default |
|---|---|---|
| select group | choose from accessible groups | owner selection |
| add participant | direct add only | approval required; privacy-restricted members skipped, no link |
| add bot to group | request/invite selected identity | existing admin action + owner approval |
| make bot admin | request promotion | existing admin promotes; role must be verified |
| ban/remove member | remove participant | approval required |
| change group name | update subject | approval required |
| change description | update description | approval required |
| lock group | admins-only messaging | approval required |
| unlock group | all-participant messaging | approval required |
| admins only edit info | restrict group-info edits | approval required |
| members can edit info | restore participant edits | approval required |

## Local mock tests

Run `npm test` from `server/whatsapp-agent`. Tests cover policy decisions, normalized membership events, group-selection planning, and direct-add outcome handling; they do not connect to WhatsApp or mutate a real group.

## Not yet implemented

The Flutter app includes a Demo Mode dashboard (groups, rules, approvals, emergency stop and logs); its sample groups and actions are local only. LangGraph policy/approval orchestration is implemented and covered by Node tests. No QR/pairing flow, Baileys socket, live group discovery, live direct-add, admin promotion, live group mutation, Supabase persistence, deployment or APK release is included yet.
