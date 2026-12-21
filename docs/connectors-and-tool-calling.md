# ETUZA AI Connectors and Tool Calling

## Telegram personal account

ETUZA AI uses the personal Telegram MTProto session already supported by the ETUZA Tunnel Plus website. This is not a BotFather bot.

1. Configure Telegram API ID and API HASH in ETUZA HUB → Telegram Account settings. Credentials are encrypted by the server.
2. Open ETUZA AI → Connectors → Telegram Personal Account.
3. Sign in with an ETUZA admin account. The existing \`api/telegram-auth.js\` endpoint requires \`app_metadata.role = admin\`.
4. Enter the phone number in international format, including country code.
5. Enter the Telegram login code. Enter the Telegram 2-Step Verification password if requested.
6. After connection, open Telegram Account Tools to list chats, read the latest messages and send a message after explicit confirmation.

The website and ETUZA AI currently share the one Telegram session stored in \`hub_telegram_settings\`. Disconnecting from ETUZA AI logs out that same account from ETUZA HUB too, and Telegram channel imports stop. The UI warns and asks for confirmation before disconnecting. A separate AI-only Telegram identity requires a separate encrypted session record.

Never log, display or commit login codes, 2-Step Verification passwords, API HASH values or session strings. Message text is returned to the signed-in admin UI and is not written to usage logs.

## WhatsApp Linked Device

ETUZA AI now has a live QR-pairing implementation for the owner's existing WhatsApp account. Open ETUZA AI → Connectors → WhatsApp Linked Device → Link WhatsApp kwa QR. Scan the displayed QR inside WhatsApp → Linked Devices → Link a Device. The QR is sensitive; never share it.

The integration uses Baileys, an unofficial WhatsApp Web protocol client, not an official Meta API. It can stop working when WhatsApp changes its protocol, and WhatsApp may restrict accounts for unofficial clients. The user explicitly accepted this risk for the personal Linked Device flow. Do not describe the integration as Meta-authorized.

Auth credentials and Signal keys are stored in dedicated Supabase tables with AES-256-GCM encryption using the server-only Vercel secret \`WHATSAPP_SECRET_ENCRYPTION_KEY\`. A database lease prevents duplicate concurrent sessions. The session is separate from the Telegram session; disconnecting WhatsApp does not log the Telegram account out or stop ETUZA HUB channel imports.

The Android app lists only groups that the linked account already belongs to. Each group starts read-only until the owner adds it to the allowlist. Admin-level operations are only available if the linked WhatsApp account is already a group admin, confirmed against live group metadata. The account cannot promote itself.

Group actions (direct-add/remove participant, change subject/description, announcement-only mode and group-info edit restrictions) require a per-action owner confirmation and a server-side policy check. Direct-add only: if WhatsApp privacy prevents adding a member, ETUZA skips that person and never sends an invitation link. Server-side Emergency Stop overrides approvals and blocks all group mutations. Actions and outcomes are recorded in the protected audit table, without message text or stored chat history.

The Vercel WebSocket reuses the existing \`api/telegram-auth.js\` route to preserve the project’s serverless function count. Vercel Hobby connections have a 300-second maximum invocation duration, so Android schedules reconnects before the limit and restores encrypted session state. Live event monitoring still depends on the Android app being open and able to reconnect; it is not an always-on background worker. For continuous group monitoring while the phone app is closed, move the worker to an always-on host.

The code is implemented but still requires a successful deployment, Android APK build, first real-device QR pairing, reconnect verification and carefully controlled test-group checks. See \`docs/whatsapp-group-agent.md\` for current implementation scope and verification checklist.

## Dynamic tool catalog and web search

ETUZA Tools uses Composio's \`COMPOSIO_SEARCH_TOOLS\` meta-tool to discover actions on demand. The Android app does not load thousands of tool schemas at startup.

The current Composio public catalog lists more than 2,500 toolkits, with different numbers of executable actions in each toolkit. The catalog changes over time; do not hardcode a claim that the total action count is exactly 4,000. Search by use case and show the actual tools returned by the connected catalog.

The app includes quick searches for:
- Website Search — dynamically discover an available web-search provider such as Exa, Tavily, Firecrawl or SerpAPI.
- News Search — dynamically discover a current news-search action and return publication dates and URLs.
- Scrape Website — discover Firecrawl, Apify or another suitable page-extraction action.
- Deep Research — discover web search and page-content actions such as Exa search and content retrieval.

Composio's \`COMPOSIO_SEARCH_TOOLS\` requires \`queries\` and a \`session\` context. It returns tool schemas, a plan and connection status. Search is performed again when the task changes. Tool execution requires the user to review the schema/arguments and confirm before an action runs.

## Required server configuration

Add the following server-only environment variable to the Vercel project \`etuza-tunnel-plus-web\`:

- \`COMPOSIO_API_KEY\` — API key created from the Composio dashboard.

Set it for Production (and Preview/Development if those environments are used). Do not use a \`VITE_\` prefix, put the key in Flutter, or commit it to GitHub. The API returns \`COMPOSIO_NOT_CONFIGURED\` until this secret is present.

The existing \`api/ai-chat.js\` route handles normal AI chat and Composio \`agentAction\` requests. The existing \`api/telegram-auth.js\` route also handles Telegram account tools, reusing the Telegram account session. This avoids adding new serverless routes. The two ETUZA Tunnel SOCKS5 proxy API routes and existing proxy functionality are preserved.

## Tool approvals and privacy

Search tools are read-only unless their selected action says otherwise. Sending messages, changing records, deleting data or taking other externally visible actions requires explicit confirmation in ETUZA AI. Never treat HTTP 200 alone as proof that an external action succeeded; inspect the tool result status.

Some Composio actions require a connected third-party account or provider API key. Instant tools may also consume Composio balance; check current pricing and account balance before high-volume use.


## Chat-driven personal account actions (implementation branch)

The main ETUZA AI chat now has a messaging planner path: the user describes an account task in natural language, the planner selects an allowlisted WhatsApp or Telegram operation, and the chat renders action cards. Read-only cards can run directly; account changes and outgoing messages require a separate confirmation in the chat. The backend checks the ETUZA Admin role and the connected account session again before execution.

Initial supported Telegram actions: get profile, list dialogs/contacts, read recent messages, send a message, change first/last name or bio, change username, set/remove profile photo, change group/channel title and photo, mark read, pin a message and edit a message.

Initial supported WhatsApp actions: get profile, change profile name/About/photo, list groups, send a message to an explicitly named contact or group, rename a group, change group description, add/remove one participant and change group announcement/info-edit settings. Group mutation still requires the existing allowlist, actual group-admin role, owner confirmation and Emergency Stop policy.

Image actions use a JPG, PNG or WEBP attachment selected in the chat. The app forwards the selected image only for the requested photo action, with a 2 MB per-image limit.

Important limits:
- This implementation is in a feature branch and has not yet passed a full deployed end-to-end account test.
- Telegram inbox/dialog and recent-message retrieval is supported through the personal MTProto session.
- WhatsApp persistent inbox history/chat listing is not yet implemented. The current WhatsApp one-shot action worker can send messages and manage profile/groups, but does not yet retain or browse all private conversations. A protected message-store schema and a message ingestion worker are required.
- Scheduled or repeating account commands that continue after the phone app closes are not yet implemented. They require a separate persisted schedule/job schema and a server-side worker/cron. No background task should be claimed until that infrastructure is approved, deployed and tested.
- WhatsApp uses Baileys, an unofficial WhatsApp Web protocol client, not an official Meta API. It may break or face account restrictions if WhatsApp changes its protocol.
- No account deletion, session export, mass unsolicited messaging, or privacy bypass action is exposed.
