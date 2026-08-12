# Chatwoot compatibility

An honest matrix. A row marked **not yet tested** means exactly that: nobody has run
this combination end to end from an empty database. An untested row that says so is
more useful than a green checkmark nobody earned.

If you run a combination that is not listed, please
[open an issue](../../issues/new?template=setup-problem.yml) with the result, whether it
worked or not. Failures are the more valuable report.

| Chatwoot | Honours `WHATSAPP_CLOUD_BASE_URL` | Inbox creation | Template sync | Status |
|---|---|---|---|---|
| 4.x | expected yes | not yet tested | not yet tested | **not yet tested** |
| 3.x | expected yes | not yet tested | not yet tested | **not yet tested** |
| 2.x and earlier | **no** | n/a | n/a | needs the patch below |

## The pre-3.x problem

Chatwoot releases before 3.x ignore `WHATSAPP_CLOUD_BASE_URL` and call
`graph.facebook.com` unconditionally. Two options:

1. **Upgrade.** This is the right answer. A patched image has to be re-patched on every
   Chatwoot release, forever.
2. **Patch**, if upgrading is genuinely not available to you. In
   `app/services/whatsapp/providers/whatsapp_cloud_service.rb`, make `api_base_path`
   read:

   ```ruby
   ENV.fetch('WHATSAPP_CLOUD_BASE_URL', 'https://graph.facebook.com')
   ```

   Rebuild the image and restart both the web and the Sidekiq containers.

## Graph API version

ZapClaw accepts any version segment in the path and routes to the version it is pinned
to, currently `v25.0`. So a Chatwoot release that hardcodes `v19.0` or `v22.0` in its
URLs still works, and you do not need to match versions.

## What is being asserted here, and what is not

**Asserted**, because it is how the compatibility layer is built: the request bodies,
response shapes and error envelope match the Graph API, and the API key is accepted as
`X-API-Key`, as `Authorization: Bearer` and as `?access_token=`.

**Not asserted**: that any specific Chatwoot release has been run end to end against it
by the maintainer. Run `scripts/preflight.sh` first. It exercises every call Chatwoot
makes during inbox creation and template sync without sending a message to anybody, so a
clean run tells you the ZapClaw side answers those calls before you change anything in
Chatwoot. It does not exercise the inbound direction.
