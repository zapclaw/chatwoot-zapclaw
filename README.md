# Chatwoot on the official WhatsApp Cloud API, without Meta App Review

Connect **Chatwoot self-hosted** to the **official WhatsApp Cloud API** through
[ZapClaw](https://zapclaw.app), a WhatsApp gateway that speaks Meta's dialect. Two
environment variables and a restart. No code changes, no fork, no Meta app of your own.

> ZapClaw is a WhatsApp Business API gateway for the official Meta Cloud API. This
> repository is the reference setup for its Chatwoot compatibility mode.

## The problem this solves

Chatwoot ships a native **WhatsApp Cloud** channel. Pointing it at Meta directly means
you personally go through Meta App creation, Business Verification and Tech Provider
onboarding before you can connect a single number. For an agency onboarding clients,
that is the whole project, and it happens before any customer value exists.

ZapClaw exposes a Meta-compatible REST surface. Chatwoot's own
`WhatsappCloudService` talks to it unmodified, because the request bodies, response
shapes and error envelope are the same ones the Graph API returns. Your customers
connect their numbers through ZapClaw's Embedded Signup, which runs on Meta's official
Coexistence flow, so the number keeps working in the WhatsApp Business app on the phone at
the same time.

## What changes on your side

```diff
# chatwoot/.env
+ WHATSAPP_APP_SECRET=whsec_your_signing_secret
+ WHATSAPP_CLOUD_BASE_URL=https://api.zapclaw.app
```

That is the entire diff. `WHATSAPP_APP_SECRET` is what Chatwoot uses to verify the
`X-Hub-Signature-256` on inbound webhooks. `WHATSAPP_CLOUD_BASE_URL` sends Chatwoot's
outbound calls to ZapClaw instead of `graph.facebook.com`.

See [`.env.example`](.env.example) and
[`docker-compose.example.yml`](docker-compose.example.yml).

## Setup

1. **Create a ZapClaw account** at [zapclaw.app](https://zapclaw.app) and connect your
   WhatsApp number through Embedded Signup. You do not create a Meta app.
2. **Create an API key** under *API Keys* and copy it. It is shown once.
3. **Point ZapClaw at Chatwoot.** In *Webhook*, fill the **Chatwoot** section with your
   Chatwoot base URL, for example `https://chatwoot.your-domain.com`. ZapClaw appends
   `/webhooks/whatsapp/<phone_number_id>` itself. Save. ZapClaw then shows the signing
   secret and a ready-to-copy two-line env block on that same page; both appear only
   after you save.
4. **Paste that block** on your Chatwoot host and restart Chatwoot. Restart the
   Sidekiq workers too, not only the web pods.
5. **Create the inbox** in Chatwoot: *Inboxes* then *WhatsApp* then *WhatsApp Cloud*.
   - **Phone Number ID** and **Business Account ID**: both on the ZapClaw webhook page.
   - **API key / Access token**: your ZapClaw API key.
   - **Webhook verify token**: anything. ZapClaw does not read this field, because Meta
     sits upstream of ZapClaw, not of Chatwoot.
6. **Send a test message** from the inbox. It appears in Chatwoot and in the ZapClaw
   dashboard at the same time.

## Verify before you configure anything

Run the preflight. It performs the checks that fail in practice, in the order they fail,
**without sending a message to anybody**:

```sh
ZAPCLAW_API_KEY=zc_live_xxx ./scripts/preflight.sh <waba_id> <phone_number_id>
```

It checks the `phone_numbers` lookup Chatwoot makes when creating the inbox, the template
sync, and that the auth header styles are accepted. A clean run means the ZapClaw side
answers those calls, so a send that fails after this is Chatwoot configuration and not
credentials. It says nothing about the inbound direction, which depends on the signing
secret and the base URL.

To actually send a message, [`scripts/send-test-message.sh`](scripts/send-test-message.sh)
sends one text through the Meta-compatible endpoint using the exact header style
Chatwoot uses:

```sh
./scripts/send-test-message.sh <phone_number_id> <recipient_e164> zc_live_your_key
```

Or by hand:

```sh
curl -X POST https://api.zapclaw.app/v25.0/<phone_number_id>/messages \
  -H "Authorization: Bearer zc_live_xxx" \
  -H "Content-Type: application/json" \
  -d '{
    "messaging_product": "whatsapp",
    "to": "5511999999999",
    "type": "text",
    "text": { "body": "Hello from ZapClaw" }
  }'
```

```json
{
  "messaging_product": "whatsapp",
  "contacts": [{ "input": "5511999999999", "wa_id": "5511999999999" }],
  "messages": [{ "id": "wamid.HBg...", "message_status": "accepted" }]
}
```

A 200 means your key and your number work against the endpoint Chatwoot calls, over the
same code path. It does not prove the whole flow: inbound depends on the signing secret
and the base URL, both covered in [`docs/troubleshooting.md`](docs/troubleshooting.md).

## Endpoints exposed

These mirror the Graph API exactly.

| Method | Path | Use |
|---|---|---|
| `POST` | `/v25.0/{phone_number_id}/messages` | Send any message type |
| `POST` | `/v25.0/{phone_number_id}/media` | Upload outbound media (multipart) |
| `GET` | `/v25.0/{media_id}` | Resolve an inbound media id to a download URL |
| `GET` | `/v25.0/{waba_id}/message_templates` | List templates |
| `GET` | `/v25.0/{waba_id}/phone_numbers` | List numbers. Chatwoot calls this when creating the inbox |

The API key is accepted three ways, because Chatwoot is not consistent about which it
sends: `Authorization: Bearer` on message sends, and `?access_token=` in the query string
on channel validation and template sync. `X-API-Key`, the native ZapClaw style, also
works. All three reach the same handler.

## Chatwoot and your own automation, at the same time

You do not have to choose. Chatwoot and a native endpoint are **independent
destinations**, each with its own URL, signing secret and on/off switch, and both can
be active on the same number. A common setup is Chatwoot for human support plus a
native endpoint driving automation. Every inbound message is delivered to each, in the
shape that destination expects. Turning one on never disables the other.

| | Native | Chatwoot |
|---|---|---|
| Best for | Custom backend, CRM, n8n, Make, Zapier | Chatwoot self-hosted |
| Inbound payload | ZapClaw envelope `{ event, data, account }` | Raw Meta envelope `{ object, entry[] }`, see [`examples/`](examples/inbound-payload.json) |
| Inbound signature | `X-ZapClaw-Signature` | `X-Hub-Signature-256` |
| Outbound API | `/api/v1/send/*` with `X-API-Key` | `/v25.0/{phone_id}/messages` with Bearer |
| Media URLs | Enriched with `media_url` | Resolve via `GET /v25.0/{media_id}` |
| Chatwoot env changes | none | 2 vars and a restart |
| Code you write | the webhook handler | none |

## Limits you should know before you commit

Most of these come from Meta's Coexistence mode, not from ZapClaw, and no provider can
lift them:

- **Throughput is fixed at 20 messages per second.** A higher WhatsApp messaging tier
  raises the daily unique-recipient count, not the per-second rate. The ZapClaw Free plan
  is additionally capped at 1 message per second; paid plans run at the full 20. That cap
  is ours, not Meta's.
- **Messages the business sends from WhatsApp for Windows or WearOS do not generate
  webhooks.** Replies sent from the WhatsApp Business app on Android or iOS are
  reported normally. This is an unavoidable data gap.
- **No voice or video calls, no group messages, no ephemeral or view-once messages, and
  no Official Business Account green badge.**
- Running on the official API removes the ban risk that comes from reverse-engineered
  WhatsApp Web clients. It does **not** make an account unbannable: Meta can still
  restrict a WhatsApp Business Account for quality, policy or verification reasons, and
  ZapClaw surfaces that as a `403` and through the `account.*` webhook family.

## Tested versions

See [`docs/compatibility.md`](docs/compatibility.md). It is honest about which Chatwoot
releases have actually been run end to end and which have not. If you run a combination
that is not listed, an issue reporting the result is genuinely useful, especially a
failure.

## Troubleshooting

Seven failure patterns and their fixes are in
[`docs/troubleshooting.md`](docs/troubleshooting.md). Start there before reading Chatwoot logs:
ZapClaw logs every webhook delivery with the raw response Chatwoot returned, which
usually pinpoints the problem faster.

Opening an issue? Read [`SECURITY.md`](SECURITY.md) first. Issues are public and
permanently mirrored, so never paste an API key, a signing secret, a real phone number
or a customer webhook URL into one. `scripts/preflight.sh` prints no key and no signing
secret, but it does echo the ids you passed it, so redact those if the number is a
client’s.

## Links

- [ZapClaw](https://zapclaw.app), the WhatsApp gateway this repository configures
- [Full Chatwoot setup guide](https://zapclaw.app/docs.html#chatwoot)
- [API and webhook reference](https://zapclaw.app/docs.html)
- [OpenAPI specification](https://zapclaw.app/openapi.yaml)
- [Chatwoot](https://www.chatwoot.com/)
- Portuguese version of this document: [README.pt-BR.md](README.pt-BR.md)

## License

MIT. See [LICENSE](LICENSE).

This repository is maintained by ZapClaw and is not affiliated with or endorsed by
Chatwoot or Meta. WhatsApp is a trademark of Meta Platforms, Inc.
