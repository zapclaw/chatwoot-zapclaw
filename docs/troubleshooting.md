# Troubleshooting

Start here, not in the Chatwoot logs. ZapClaw records every webhook delivery together
with the raw response Chatwoot returned. Open **Logs** in the ZapClaw dashboard: the
status code and body Chatwoot sent back usually names the problem directly, while the
Chatwoot side often only shows that something was rejected.

---

## Chatwoot rejects every webhook with 401, or logs a signature mismatch

`WHATSAPP_APP_SECRET` on Chatwoot does not match the **signing secret** on the ZapClaw
webhook page.

It has to match byte for byte. Trailing whitespace counts. A quoted value in a `.env`
file counts, because Docker Compose passes the quotes through as part of the string.
Re-paste using the copy button in the dashboard rather than selecting the text.

```sh
# Confirm what the container actually received, not what the file says
docker compose exec rails printenv WHATSAPP_APP_SECRET | cat -A | tail -1
```

`cat -A` marks the end of the line with `$`. Anything between the last secret character
and that `$` is the bug.

---

## Chatwoot returns 404 for every webhook

ZapClaw posts to `<your-base>/webhooks/whatsapp/<phone_number_id>`. That route only
exists in Chatwoot **after** an inbox of type *WhatsApp Cloud* has been created for that
phone number ID.

Create the inbox first, then send another message to the number from a real phone.
Ordering matters here, and the error is silent in the other direction: creating the inbox
succeeds even though no webhook has ever arrived.

Send a real message rather than using the Replay button in the dashboard Logs. Replay
currently reposts in native mode, so for a Chatwoot destination it targets the bare base
URL with the wrong signature header, and its failure tells you nothing about the inbox.

---

## Outbound returns 404 from ZapClaw

The `phone_number_id` in `/v25.0/{phone_number_id}/messages` must belong to the same
ZapClaw account as the API key being used. Cross-account use is refused at the tenant
guard, and it answers 404 rather than 403 on purpose, so an unrelated account cannot
probe which numbers exist.

Check both on the *Connections* page. On an agency account, confirm you took the
key from the same client the number belongs to.

---

## Chatwoot keeps calling graph.facebook.com

Chatwoot releases before 3.x ignore `WHATSAPP_CLOUD_BASE_URL`.

Confirm which you run:

```sh
docker compose exec rails cat /app/config/app.yml | grep -i version
```

If you are on a pre-3.x release, either upgrade, or patch
`app/services/whatsapp/providers/whatsapp_cloud_service.rb` so `api_base_path` reads:

```ruby
ENV.fetch('WHATSAPP_CLOUD_BASE_URL', 'https://graph.facebook.com')
```

then rebuild the image and restart. Upgrading is the better answer: a patched image has
to be re-patched on every Chatwoot release forever.

---

## The inbox is stuck on "Connecting" or "Pending"

Almost always Chatwoot still calling Meta directly because the environment change has
not reached the process doing the work.

Restart the **Sidekiq workers**, not only the web containers. Webhook subscription and
outbound sending run in Sidekiq, so a web-only restart produces exactly this symptom: a
UI that looks configured and a channel that never connects.

```sh
docker compose restart sidekiq rails
docker compose exec sidekiq printenv WHATSAPP_CLOUD_BASE_URL
```

The second command is the real check. If it prints nothing, the variable is set on the
wrong service in your compose file.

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

The full setup guide, with the field-by-field comparison of the native and Chatwoot
destinations, is at <https://zapclaw.app/docs.html#chatwoot>.
