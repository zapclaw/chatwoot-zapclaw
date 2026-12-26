# Chatwoot on the official WhatsApp Cloud API without Meta App Review, with the number still on your phone

Run **Chatwoot self-hosted** on the **official WhatsApp Cloud API** while the same
number keeps working in the **WhatsApp Business app** on your phone, through WhatsApp
Coexistence. [ZapClaw][home] is a WhatsApp Business API gateway on Meta's official Cloud
API: it connects the number and answers Chatwoot's built-in WhatsApp Cloud channel in
Meta's own format, so there is nothing to fork and no code to change.

**[Start free][register]** · [Chatwoot guide][docs] · [Pricing][pricing] · [Português](README.pt-BR.md)

## What ZapClaw adds

- **The number stays on the phone.** With Coexistence the WhatsApp Business app keeps
  working alongside Chatwoot. Meta opens Coexistence only to Tech Providers and
  Solution Partners ([Meta][meta-coex]).
- **Your clients' numbers, without a Meta app of your own.** An app that other
  businesses use needs Advanced access through Meta's App Review
  ([Meta][meta-review]). Your clients connect through ZapClaw's Embedded Signup instead.
- **Chatwoot and your own automation on the same number.** Chatwoot and a native
  webhook are separate destinations, and both can be on at once.

## When to go straight to Meta

If it is your own number and you do not need it in the WhatsApp Business app, connect
Chatwoot to the Cloud API directly. Meta does not ask a business that uses the API for
itself for App Review ([Meta][meta-review]), there is no platform fee, and Chatwoot's
WhatsApp Cloud channel already does it.

## Setup

Written for Chatwoot 4.18 and later. Older releases: [docs/compatibility.md](docs/compatibility.md).

1. **[Sign up at ZapClaw][register]** (free trial of 2,000 messages sent and received,
   once, with no card and no deadline) and connect your number through Embedded Signup.
2. **API Keys:** create a key for Chatwoot and copy it now. It is shown once.
3. **Webhook, Chatwoot section:** set the URL to your Chatwoot base, for example
   `https://chatwoot.your-domain.com`, and save. ZapClaw appends
   `/webhooks/whatsapp/<phone_number_id>` itself, then shows the signing secret and,
   for each connected number, the inbox command from step 6 with your values filled in.
4. **On the Chatwoot host,** add this variable to the web service **and** the Sidekiq
   worker (`rails` and `sidekiq` in Chatwoot's Compose file), then restart both:

   ```sh
   WHATSAPP_CLOUD_BASE_URL=https://api.zapclaw.app
   ```

   It applies to the whole install: every WhatsApp Cloud inbox on that Chatwoot sends
   through ZapClaw. Replies go out from Sidekiq, so a worker without it keeps calling
   Meta. See [`docker-compose.example.yml`](docker-compose.example.yml).
5. **In Chatwoot,** signed in as an administrator, copy your *Access Token* from
   *Profile Settings*. Your account ID is the number after `/app/accounts/` in the
   address bar.
6. **Create the inbox through Chatwoot's API,** once per number:

   ```sh
   curl -X POST "https://chatwoot.your-domain.com/api/v1/accounts/<ACCOUNT_ID>/inboxes" \
     -H "api_access_token: <CHATWOOT_ACCESS_TOKEN>" \
     -H "Content-Type: application/json" \
     -d '{
       "name": "WhatsApp",
       "channel": {
         "type": "whatsapp",
         "phone_number": "+5511999999999",
         "provider": "whatsapp_cloud",
         "provider_config": {
           "api_key": "zc_live_xxx",
           "phone_number_id": "<PHONE_NUMBER_ID>",
           "business_account_id": "<WABA_ID>",
           "source": "manual_setup_v2",
           "app_secret": "<CHATWOOT_SIGNING_SECRET>"
         }
       }
     }'
   ```

   - `phone_number`: your WhatsApp number in E.164. Chatwoot finds the inbox for each
     incoming message by this number and the `phone_number_id`.
   - `app_secret`: the signing secret from step 3. It turns on Chatwoot's signature
     check; an inbox without it accepts unsigned requests.
   - `source: manual_setup_v2` stops Chatwoot from trying to register the number at
     `graph.facebook.com`.

   Do not use *Inboxes → Add Inbox → WhatsApp → WhatsApp Cloud*. Since Chatwoot 4.18
   that screen checks the key at `graph.facebook.com`, which rejects a ZapClaw key with
   *Invalid OAuth access token*.
7. **Add your agents** in the inbox's *Collaborators* tab. An inbox created through the
   API starts with none.
8. **Press *Send test event*** in ZapClaw's Chatwoot section, then send a WhatsApp
   message to the number. It shows up in Chatwoot.

### Followed an earlier version of this guide?

It had you put `WHATSAPP_APP_SECRET` in Chatwoot's environment and create the inbox from
the screen. Chatwoot ignores that variable on a standard install, and an inbox without
`app_secret` accepts unsigned webhooks. Remove the variable and add the secret to each
inbox, for example from the Rails console
(`docker compose exec rails bundle exec rails console`):

```ruby
channel = Inbox.find(<INBOX_ID>).channel
channel.update!(provider_config: channel.provider_config.merge('app_secret' => '<CHATWOOT_SIGNING_SECRET>'))
```

The inbox ID is the number after `/settings/inboxes/` in the inbox's settings. The
API way is in [the guide][docs-app-secret].

## Check your key before touching Chatwoot

```sh
ZAPCLAW_API_KEY=zc_live_xxx ./scripts/preflight.sh <waba_id> <phone_number_id>
```

It runs the lookups Chatwoot makes when it creates the inbox and checks that your key
is accepted, without sending a message to anybody.
[`scripts/send-test-message.sh`](scripts/send-test-message.sh) sends one real text the
way Chatwoot does.

## How it works

ZapClaw posts the raw Meta webhook payload to Chatwoot, signed with
`X-Hub-Signature-256` (see [`examples/`](examples/inbound-payload.json)), and answers the
Graph API calls Chatwoot makes:

| Method | Path | Use |
|---|---|---|
| `POST` | `/v25.0/{phone_number_id}/messages` | Send any message type |
| `POST` | `/v25.0/{phone_number_id}/media` | Upload outbound media |
| `GET` | `/v25.0/{media_id}` | Resolve an inbound media id to a download URL |
| `GET` | `/v25.0/{waba_id}/message_templates` | Template sync and credential check |
| `GET` | `/v25.0/{waba_id}/phone_numbers` | Called when the inbox is created |

Any version segment works. The API key is accepted as `Authorization: Bearer`,
`?access_token=` or `X-API-Key`.

## Limits

These come from Meta's Coexistence, and no provider can lift them:

- 20 messages per second per number, whatever your messaging tier.
- No groups, voice or video calls, ephemeral or view-once messages, and no green badge.
- Messages the business sends from WhatsApp for Windows or WearOS are not reported to
  the API.

Running on the official API removes the ban risk that comes from reverse-engineered
WhatsApp Web clients. It does not make an account unbannable: Meta can still restrict a
WhatsApp Business Account for quality, policy or verification reasons.

## Guides

| Question | English | Português |
|---|---|---|
| What do I need to connect a number through Coexistence? | [Requirements][req-en] | [Requisitos][req-pt] |
| Meta says my number is not eligible. What now? | [Not eligible][elig-en] | [Não elegível][elig-pt] |
| Meta asks me to delete my WhatsApp Business account. Should I? | [Don't][del-en] | [Não apague][del-pt] |
| Can I connect a German or other EU number? | [Germany and the EU][eu-en] | [Alemanha e UE][eu-pt] |
| Can my own AI read WhatsApp messages through a webhook? | [Webhook to your AI][ai-en] | [Webhook para a sua IA][ai-pt] |
| Can self-hosted Chatwoot use the official WhatsApp API without Meta App Review? | [Chatwoot on the official API][cw-en] | [Chatwoot na API oficial][cw-pt] |
| Why does Chatwoot return 401 Unauthorized to WhatsApp webhooks? | [Causes and fix][cw401-en] | [Causas e solução][cw401-pt] |

Also: the [full Chatwoot guide][docs], [pricing][pricing] and [zapclaw.app][home].

## Something not working?

[`docs/troubleshooting.md`](docs/troubleshooting.md) covers the usual failures: a 401
from Chatwoot, a 404, *Invalid OAuth access token*, replies that never leave Chatwoot.
Before opening an issue, read [`SECURITY.md`](SECURITY.md): issues are public, so never
paste a key, a secret or a real phone number.

## License

MIT. See [LICENSE](LICENSE).

This repository is maintained by ZapClaw and is not affiliated with or endorsed by
Chatwoot or Meta. WhatsApp is a trademark of Meta Platforms, Inc.

[home]: https://zapclaw.app/?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[register]: https://app.zapclaw.app/register?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[docs]: https://zapclaw.app/docs.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw#chatwoot
[docs-app-secret]: https://zapclaw.app/docs.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw#chatwoot-app-secret
[pricing]: https://zapclaw.app/pricing.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[req-en]: https://zapclaw.app/coexistence-requirements.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[req-pt]: https://zapclaw.app/pt/coexistence-requirements.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[elig-en]: https://zapclaw.app/coexistence-not-eligible.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[elig-pt]: https://zapclaw.app/pt/coexistence-not-eligible.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[del-en]: https://zapclaw.app/coexistence-delete-account.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[del-pt]: https://zapclaw.app/pt/coexistence-delete-account.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[eu-en]: https://zapclaw.app/coexistence-germany-eu.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[eu-pt]: https://zapclaw.app/pt/coexistence-germany-eu.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[ai-en]: https://zapclaw.app/whatsapp-webhook-local-ai.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[ai-pt]: https://zapclaw.app/pt/whatsapp-webhook-local-ai.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[cw-en]: https://zapclaw.app/chatwoot-whatsapp-official-api.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[cw-pt]: https://zapclaw.app/pt/chatwoot-whatsapp-official-api.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[cw401-en]: https://zapclaw.app/chatwoot-whatsapp-webhook-401.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[cw401-pt]: https://zapclaw.app/pt/chatwoot-whatsapp-webhook-401.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw
[meta-coex]: https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/onboarding-business-app-users
[meta-review]: https://developers.facebook.com/documentation/business-messaging/whatsapp/solution-providers/app-review
