#!/bin/sh
# Preflight for a Chatwoot inbox backed by ZapClaw.
#
# Runs the checks that fail in practice, in the order they fail, WITHOUT
# sending a message to anybody. Run it before you create the Chatwoot inbox.
#
# A clean run means the ZapClaw side answers the calls Chatwoot makes during
# inbox creation and template sync, so a SEND that fails after this is Chatwoot
# configuration rather than credentials. It says nothing about the inbound
# direction: messages reaching Chatwoot depend on the Chatwoot URL in ZapClaw
# and on the inbox's phone number and app_secret, all covered in
# docs/troubleshooting.md.
#
# Usage:
#   ZAPCLAW_API_KEY=zc_live_xxx ./scripts/preflight.sh <waba_id> <phone_number_id>
#
# Optional:
#   ZAPCLAW_BASE_URL=...   defaults to https://api.zapclaw.app
#
# Both ids are on the Webhook page of your ZapClaw dashboard.

set -eu

BASE="${ZAPCLAW_BASE_URL:-https://api.zapclaw.app}"
API_VERSION="${ZAPCLAW_API_VERSION:-v25.0}"

if [ "$#" -ne 2 ]; then
  echo "usage: ZAPCLAW_API_KEY=zc_live_xxx $0 <waba_id> <phone_number_id>" >&2
  exit 64
fi

WABA_ID="$1"
PHONE_NUMBER_ID="$2"

if [ -z "${ZAPCLAW_API_KEY:-}" ]; then
  echo "error: set ZAPCLAW_API_KEY in the environment, not on the command line," >&2
  echo "       so the key does not end up in your shell history." >&2
  exit 64
fi

command -v curl >/dev/null 2>&1 || { echo "error: curl is required" >&2; exit 69; }

PASS=0
FAIL=0
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

report() {
  # report <ok|no> <label> <detail>
  if [ "$1" = "ok" ]; then
    PASS=$((PASS + 1))
    printf 'PASS  %s\n' "$2"
  else
    FAIL=$((FAIL + 1))
    printf 'FAIL  %s\n' "$2"
    printf '      %s\n' "$3"
  fi
}

echo "Preflight against $BASE ($API_VERSION)"
echo "WABA $WABA_ID, phone number $PHONE_NUMBER_ID"
echo ""

# --- 1. The call Chatwoot makes FIRST, when you create the inbox --------------
# If this one fails, inbox creation fails outright and the Chatwoot UI reports
# something unhelpful about the channel.
STATUS="$(curl -sS -o "$TMP" -w '%{http_code}' \
  -H "Authorization: Bearer $ZAPCLAW_API_KEY" \
  "$BASE/$API_VERSION/$WABA_ID/phone_numbers")"

if [ "$STATUS" != "200" ]; then
  report no "phone_numbers lookup (HTTP $STATUS)" \
    "Chatwoot calls this when creating the inbox. See docs/troubleshooting.md."
elif grep -qE "\"id\"[[:space:]]*:[[:space:]]*\"?$PHONE_NUMBER_ID\"" "$TMP"; then
  report ok "phone_numbers lookup returns 200 and lists $PHONE_NUMBER_ID"
else
  report no "phone_numbers returns 200 but no number carries id $PHONE_NUMBER_ID" \
    "Either you passed the display phone number instead of the phone number id, which is the most common mix-up, or the number belongs to a different ZapClaw account than this key. Both ids are on the Webhook page."
fi

# --- 2. Template sync ---------------------------------------------------------
STATUS="$(curl -sS -o "$TMP" -w '%{http_code}' \
  -H "Authorization: Bearer $ZAPCLAW_API_KEY" \
  "$BASE/$API_VERSION/$WABA_ID/message_templates")"

if [ "$STATUS" = "200" ]; then
  report ok "message_templates returns 200 (Chatwoot template sync)"
else
  report no "message_templates (HTTP $STATUS)" \
    "Chatwoot syncs templates on a schedule; a failure here shows up as an empty template list, not as an error."
fi

# --- 3. Both auth styles are accepted -----------------------------------------
# Chatwoot is not consistent about which header it sends, so both must work.
# We post a DELIBERATELY INVALID body: a 400 proves authentication succeeded and
# validation rejected the payload. Nothing is sent to anybody.
check_auth() {
  # check_auth <label> <header>
  STATUS="$(curl -sS -o /dev/null -w '%{http_code}' -X POST \
    "$BASE/$API_VERSION/$PHONE_NUMBER_ID/messages" \
    -H "$2" -H 'Content-Type: application/json' \
    -d '{"messaging_product":"whatsapp"}')"

  case "$STATUS" in
    401) report no "$1 rejected the key (HTTP 401)" "Create a fresh key in the dashboard; a key is shown once, so a truncated paste is the usual cause." ;;
    403) report no "$1 returned 403" "Meta has restricted this WhatsApp Business Account, or the client is archived." ;;
    404) report no "$1 returned 404" "The phone_number_id does not belong to the same account as this key." ;;
    400|422) report ok "$1 accepted (HTTP $STATUS on an intentionally invalid body, which is correct)" ;;
    *) report no "$1 returned an unexpected HTTP $STATUS" "Expected 400 on a deliberately invalid body." ;;
  esac
}

check_auth "auth via Authorization: Bearer (what Chatwoot sends)" "Authorization: Bearer $ZAPCLAW_API_KEY"
check_auth "auth via X-API-Key (native style)" "X-API-Key: $ZAPCLAW_API_KEY"

# --- verdict ------------------------------------------------------------------
echo ""
if [ "$FAIL" -eq 0 ]; then
  echo "$PASS passed, 0 failed."
  echo "The ZapClaw side answers every call Chatwoot makes to create the inbox."
  echo "Create it now with the API call in README.md, step 6, not from the"
  echo "WhatsApp Cloud screen. If messages later fail to ARRIVE in Chatwoot, that"
  echo "is the Chatwoot URL in ZapClaw or the inbox's phone number or app_secret,"
  echo "not this. See docs/troubleshooting.md."
  exit 0
fi

echo "$PASS passed, $FAIL FAILED."
echo "Fix the failures above before creating the inbox. Configuring Chatwoot on"
echo "top of a failing preflight produces symptoms that look like Chatwoot bugs."
echo "See docs/troubleshooting.md."
exit 1
