#!/bin/sh
# Sends one WhatsApp text message through ZapClaw's Meta-compatible endpoint, using
# the exact header style Chatwoot's WhatsappCloudService sends.
#
# Run this BEFORE touching your Chatwoot configuration. It exercises the same code
# path Chatwoot will use, so a 200 here means sending works and a later send failure
# is on the Chatwoot side. A failure here is a ZapClaw credential or number problem,
# and no amount of Chatwoot configuration will fix it.
#
# Usage:
#   ./scripts/send-test-message.sh <phone_number_id> <recipient_e164> <zapclaw_api_key>
#
# Example:
#   ./scripts/send-test-message.sh 123456789012345 5511999999999 zc_live_xxxxxxxx
#
# The phone_number_id is on the Webhook page of your ZapClaw dashboard.

set -eu

BASE="${ZAPCLAW_BASE_URL:-https://api.zapclaw.app}"
API_VERSION="${ZAPCLAW_API_VERSION:-v25.0}"

if [ "$#" -ne 3 ]; then
  echo "usage: $0 <phone_number_id> <recipient_e164> <zapclaw_api_key>" >&2
  echo "" >&2
  echo "  phone_number_id   from the ZapClaw dashboard, Webhook page" >&2
  echo "  recipient_e164    digits only, country code first, e.g. 5511999999999" >&2
  echo "  zapclaw_api_key   starts with zc_live_" >&2
  exit 64
fi

PHONE_NUMBER_ID="$1"
RECIPIENT="$2"
API_KEY="$3"

# Fail early on the two mistakes that produce a confusing 400 later.
case "$RECIPIENT" in
  *[!0-9]*)
    echo "error: recipient must be digits only, no +, spaces, dashes or parentheses." >&2
    echo "       got: $RECIPIENT" >&2
    exit 64
    ;;
esac

case "$API_KEY" in
  zc_live_*) ;;
  *)
    echo "warning: the API key does not start with zc_live_. Continuing anyway." >&2
    ;;
esac

URL="$BASE/$API_VERSION/$PHONE_NUMBER_ID/messages"
echo "POST $URL"
echo ""

RESPONSE_FILE="$(mktemp)"
trap 'rm -f "$RESPONSE_FILE"' EXIT

STATUS="$(
  curl -sS -o "$RESPONSE_FILE" -w '%{http_code}' -X POST "$URL" \
    -H "Authorization: Bearer $API_KEY" \
    -H "Content-Type: application/json" \
    -d "{
      \"messaging_product\": \"whatsapp\",
      \"to\": \"$RECIPIENT\",
      \"type\": \"text\",
      \"text\": { \"body\": \"Smoke test from the ZapClaw Chatwoot bridge.\" }
    }"
)"

echo "HTTP $STATUS"
cat "$RESPONSE_FILE"
echo ""
echo ""

case "$STATUS" in
  200|201)
    echo "OK. Chatwoot sends through this same endpoint and code path."
    echo "Next: set WHATSAPP_CLOUD_BASE_URL from .env.example on Chatwoot's web and"
    echo "Sidekiq services, restart both, and create the inbox with the API call in"
    echo "README.md, step 6."
    exit 0
    ;;
  401)
    echo "The API key was rejected. Create a fresh one in the ZapClaw dashboard under" >&2
    echo "API Keys; a key is shown only once, so a truncated paste is the usual cause." >&2
    exit 1
    ;;
  403)
    echo "Either Meta has restricted this WhatsApp Business Account, or the key belongs" >&2
    echo "to a client archived in a ZapClaw agency account." >&2
    exit 1
    ;;
  404)
    echo "The phone_number_id is unknown, or it does not belong to the same ZapClaw" >&2
    echo "account as this API key. Cross-account use is refused at the tenant guard." >&2
    echo "Check both on the Connections page." >&2
    exit 1
    ;;
  422)
    echo "The 24 hour customer service window is closed for this recipient. Send an" >&2
    echo "approved template to reopen it, or message from a number that has written to" >&2
    echo "you in the last 24 hours." >&2
    exit 1
    ;;
  *)
    echo "Unexpected status. The response body above carries the reason." >&2
    exit 1
    ;;
esac
