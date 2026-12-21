# ETUZA AI Connectors and Tool Calling

## Overview

The Android app has one Connectors section for Telegram and WhatsApp. The ETUZA Tools screen searches Composio's catalogue when a task is described, displays matching tool names and input schemas, and lets the user review JSON arguments before execution.

The integration uses Composio's session API so the server does not load the complete app/tool catalogue into the Android app. Search and execution remain tied to the signed-in ETUZA anonymous Supabase user. Tool execution requires explicit confirmation in the app.

## Required server configuration

Add this server-only environment variable to the Vercel project etuza-tunnel-plus-web:

- COMPOSIO_API_KEY — API key created from the Composio dashboard.

Set it for Production (and Preview/Development if those environments are used). Do not use a VITE_ prefix, put the key in Flutter, or commit it to GitHub. The API returns COMPOSIO_NOT_CONFIGURED until this secret is present.

The existing api/ai-chat.js route handles both normal AI chat and agentAction requests. This intentionally keeps the Vercel Hobby project within its 12-serverless-function limit; do not add another API file for this feature without checking the plan's function limit.

## Telegram setup

1. Open Telegram and talk to @BotFather.
2. Create a bot with /newbot and copy the bot token.
3. In ETUZA AI, open Connectors → Telegram Bot → Unganisha Telegram.
4. In the Composio dashboard, create an Auth Config for the Telegram toolkit using the API Key authentication type. This is a one-time project setup.
5. The app opens the Composio Telegram connection page. Complete the Telegram API-key connection there. The bot token belongs in that secure connection form, never in an ETUZA chat or source file.
6. Add the bot to the group or channel it should work with. Grant only the permissions it needs.

This connector controls a Telegram bot, not the user's personal Telegram account. What the bot can read or change depends on which chats it joins and the rights it is granted.

## Tool calling

Search with a plain-language task such as: send a Telegram message to my group. Composio returns matching tools and their input schema. Select one, enter the required JSON arguments, review them, and confirm before running. A completed result is shown in ETUZA AI.

Search dynamically rather than loading all integrations at startup. Never treat a successful HTTP response alone as proof that an external action succeeded; the API checks the tool result state.

## WhatsApp status

The existing WhatsApp Group Agent screen remains available under Connectors. It is still Demo Mode: live WhatsApp pairing and transport are not included in this Composio Telegram change.

## Important limits

- Telegram Bot API is not the same as logging in as a personal Telegram user.
- Bots must be added to relevant groups/channels and need the permissions required for the selected action.
- Some integrations or actions may require separate account authorization.
- Destructive or outward-facing tool calls should be reviewed before execution.
