# Security

## Never paste credentials into an issue

Issues here are **public and permanently mirrored**. Anything pasted into one is
scraped within minutes, and deleting the issue does not recall it.

Never include in a public issue:

- a ZapClaw API key (`zc_live_...`)
- a webhook signing secret (`whsec_...`), which is also the `app_secret` of your
  Chatwoot inboxes
- your Chatwoot access token (the `api_access_token` header)
- a real customer phone number
- a customer's webhook URL
- a WABA id or phone number id belonging to someone else

`scripts/preflight.sh` prints no API key and no signing secret. It does echo the WABA id
and the phone number id you passed it, so replace those with `REDACTED` if the number
belongs to a client. If you must show a header, redact the value.

**If you have already pasted a key somewhere public, treat it as compromised.** Revoke
it in the ZapClaw dashboard under *API Keys* and issue a new one. Deleting the comment
is not enough.

## Reporting a vulnerability

Do not open a public issue for a security problem.

Write to **[contato@zapclaw.app](mailto:contato@zapclaw.app)** with the subject line
starting `SECURITY:`. Include what you found, how to reproduce it, and what you think
the impact is. You will get an acknowledgement within three business days.

This repository is documentation and shell scripts, so most reports will concern the
ZapClaw service itself rather than this repository. Send those to the same address.

## Scope of this repository

It contains no server code and no credentials. The scripts here talk to
`https://api.zapclaw.app` using a key you supply through the environment. Read them
before running them, as you should with any script that takes an API key.
