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

The requested account model is the owner's existing WhatsApp account linked through the official WhatsApp Linked Devices QR screen, not a separate bot number.

The current WhatsApp Group Agent remains Demo Mode. It does not generate a real QR code, link a device, read chats or mutate groups. The proposed Baileys transport is an unofficial WhatsApp Web protocol client, not an official Meta API. Baileys can break when WhatsApp changes its protocol; WhatsApp warns that unofficial apps/websites may compromise the account and may lead to temporary or permanent restrictions.

Vercel Functions now support WebSockets on all plans with Fluid Compute. On Hobby, a function invocation has a maximum duration of 300 seconds (5 minutes); the socket closes at that limit. A workable implementation can reconnect and restore an encrypted Baileys auth state from durable storage, but it does not guarantee an always-on background worker when the ETUZA AI app is closed. Do not display a fake QR code or claim the account is linked until the real pairing and reconnect flow has been tested.

For any later live operation, preserve existing safeguards: owner approval for consequential group actions, verify that the linked account is a member/admin before admin operations, direct-add only, skip privacy-restricted participants, never send invite links as a fallback, and keep an emergency stop and audit log.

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
