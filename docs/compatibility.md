# Chatwoot compatibility

The setup in the [README](../README.md#setup) is written for **Chatwoot 4.18 and later**.
The same steps work on older releases, with the differences below. To see which version
you run, open `https://chatwoot.your-domain.com/api`: the response starts with
`"version"`.

| Chatwoot | Sends through ZapClaw | Checks the webhook signature | Notes |
|---|---|---|---|
| 4.18 and later | yes | yes, per inbox | Everything in the README applies as written. |
| 4.14 to 4.17 | yes | yes, per inbox | Creating the inbox also triggers a failed registration at Meta and a "connection has expired" email. Ignore it. |
| 2.15 to 4.13 | yes | **no** | Anyone who knows your Chatwoot URL can post fake inbound messages. Upgrade. |
| before 2.15 | **no** | **no** | No `WHATSAPP_CLOUD_BASE_URL`, so Chatwoot cannot send through ZapClaw. Upgrade. |

These rows come from Chatwoot's source, and the 4.18 row was also checked on a local
Chatwoot 4.18.0 install in October 2026. If you run a combination and it behaves
differently, please [open an issue](https://github.com/zapclaw/chatwoot-zapclaw/issues/new?template=setup-problem.yml) with the result. Failures
are the more valuable report.

## Calls Chatwoot still makes to Meta

`WHATSAPP_CLOUD_BASE_URL` covers sending, media, templates and the credential checks. A
few newer Chatwoot features call `graph.facebook.com` at a fixed address instead, with
the inbox's API key, which is your ZapClaw key. Meta rejects that key every time, so none
of these calls can act on your number, but they explain some of what you will see:

- **Creating the inbox:** the 4.18 guided setup (refused with *Invalid OAuth access
  token*); the older form; and, on 4.10.1 to 4.17, the API call too. The last two end in
  the "connection has expired" email.
- **Account health:** since 4.16.2, every 6 hours, and whenever you open the inbox's
  *Account Health* tab, Chatwoot asks Meta for the number's quality and status. The
  scheduled check fails quietly; the tab shows an authorization error. Messaging is not
  affected.
- **Deleting the inbox:** one call to clear the number's webhook override at Meta. It
  fails, Chatwoot logs it, and the inbox is deleted anyway.

Give Chatwoot an API key of its own, so it can be revoked without touching your other
integrations.

## Graph API version

ZapClaw accepts any version segment in the path and routes to the version it is pinned
to, currently `v25.0`. So a Chatwoot release that hardcodes `v19.0` or `v22.0` in its
URLs still works, and you do not need to match versions.

## What is being asserted here, and what is not

**Asserted**, because it is how the compatibility layer is built: the request bodies,
response shapes and error envelope match the Graph API, and the API key is accepted as
`X-API-Key`, as `Authorization: Bearer` and as `?access_token=`.

**Not asserted**: that every Chatwoot release in the table has been run end to end with
a live number. Run `scripts/preflight.sh` first. It exercises the lookups Chatwoot makes
during inbox creation and template sync without sending a message to anybody, so a clean
run tells you the ZapClaw side answers those calls before you change anything in
Chatwoot. It does not exercise the inbound direction.
