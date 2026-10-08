# Troubleshooting

Start here, not in the Chatwoot logs. ZapClaw records every webhook delivery together
with the raw response Chatwoot returned. Open **Logs** in the ZapClaw dashboard: the
status code and body Chatwoot sent back usually names the problem directly, while the
Chatwoot side often only shows that something was rejected.

---

## Chatwoot answers 401 to every delivery, or to Send test event

Either no inbox matches the number, or the inbox's `app_secret` differs from the signing
secret.

Chatwoot picks the inbox from the business phone number and the Phone Number ID inside
the payload, then checks `X-Hub-Signature-256` with that inbox's `app_secret`. Check that:

- the inbox's phone number is this WhatsApp number in E.164 (`+`, country code and
  number, no spaces);
- its `phone_number_id` is the one on the ZapClaw Chatwoot panel;
- its `app_secret` matches the *Signing secret* of the Chatwoot section byte for byte.
  Trailing whitespace counts.

After generating a new signing secret in ZapClaw, update `app_secret` on every inbox
(see [the README](../README.md#followed-an-earlier-version-of-this-guide)). Until you do,
each delivery stays in **Logs**, where you can resend it once the inbox is updated.

Send test event addresses your first connected number, so that number needs an inbox too.

`WHATSAPP_APP_SECRET` in Chatwoot's environment plays no part in this. Chatwoot ignores
it on a standard install; remove it.

---

## Chatwoot returns 404

Chatwoot serves `/webhooks/whatsapp/...` on every install, so a 404 means the request
never reached that route.

The usual cause is a URL with a path in it. Use the bare base
(`https://chatwoot.your-domain.com`, not `.../app`): ZapClaw appends
`/webhooks/whatsapp/<phone_number_id>` to it. A reverse proxy that does not forward
`/webhooks` gives the same result.

---

## "Invalid OAuth access token" when adding the inbox in Chatwoot

That is the guided WhatsApp Cloud setup of Chatwoot 4.18 checking your ZapClaw key with
Meta at a fixed `graph.facebook.com` address. Meta rejects it and the inbox is never
created.

Create the inbox with the API call in [step 6 of the README](../README.md#setup).

---

## "Your Whatsapp connection has expired" email right after creating the inbox

The inbox came from the older WhatsApp Cloud form, or your Chatwoot is older than 4.18.
Either way Chatwoot tried to register the number at `graph.facebook.com` with your ZapClaw
key, and Meta refused it.

Messages still flow, and the email is safe to ignore. The API call in the README sets
`source: manual_setup_v2`, which stops that attempt on 4.18 and later.

---

## Replies written in Chatwoot never reach WhatsApp

Chatwoot sends replies from its Sidekiq worker, so `WHATSAPP_CLOUD_BASE_URL` has to be set
there as well as on the web container, and the worker restarted.

```sh
docker compose restart sidekiq rails
docker compose exec sidekiq printenv WHATSAPP_CLOUD_BASE_URL
```

The second command is the real check. If it prints nothing, the variable is set on the
wrong service in your compose file, and Chatwoot is still sending replies to Meta.

---

## Outbound returns 404 from ZapClaw

The `phone_number_id` in `/v25.0/{phone_number_id}/messages` must belong to the same
ZapClaw account as the API key being used. Cross-account use is refused at the tenant
guard, and it answers 404 rather than 403 on purpose, so an unrelated account cannot
probe which numbers exist.

Check both on the *Connections* page. On an agency account, confirm you took the
key from the same client the number belongs to.

---

## Authentication templates fail with error 131062

Meta forbids one-tap, zero-tap and copy-code OTP templates when the recipient is
addressed by BSUID instead of a phone number.

Pass the recipient as a phone number for authentication templates. Utility and
marketing templates accept both forms.

---

## Media downloads return 410

Inbound media is served by `GET /v25.0/{media_id}`, which proxies a short-lived URL on
Meta's side. Meta expires media after roughly 30 days.

If Chatwoot holds a media id longer than that, a 410 is the correct and permanent
answer, not a transient failure to retry. Download and store the bytes at the time the
message arrives if you need them to outlive that window.

---

## Nothing above matches

Open the ZapClaw dashboard Logs, find the failing delivery, and copy the raw response
body Chatwoot returned. That string is what to search for, or to include when you write
to [contato@zapclaw.app](mailto:contato@zapclaw.app).

The full setup guide is at
<https://zapclaw.app/docs.html?utm_source=github&utm_medium=referral&utm_campaign=chatwoot-zapclaw#chatwoot>.
