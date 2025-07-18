#!/bin/bash

# ------------------------------------------------
# Extract EP list from latest 'orb-Monitored' email (plain text version)
# Author: dusan@shekel.ai
# Name: Dusan Krstic
# ------------------------------------------------

CONFIG_FILE="$HOME/.orb_secrets/graph_api.json"
TOKEN_FILE="$HOME/.orb_secrets/ms_token.json"
OUT_FILE="$HOME/.orb_data/orb_ep_list.json"

mkdir -p ~/.orb_data

access_token=$(jq -r '.access_token' "$TOKEN_FILE")

echo "Fetching latest plain text email with subject 'orb-Monitored'..."

# Fetch email list and extract the body.contentType to decide how to parse
email_payload=$(curl -s -X GET "https://graph.microsoft.com/v1.0/me/messages?\$top=10&\$orderby=receivedDateTime desc" \
  -H "Authorization: Bearer $access_token" \
  -H "Accept: application/json")

echo "$email_payload" > /tmp/mail_debug_plain.json

# Try to extract the first email with matching subject
raw_plain=$(echo "$email_payload" | jq -r '.value[] | select(.subject | contains("orb-Monitored")) | .body.content' | head -n 1)

if [[ -z "$raw_plain" || "$raw_plain" == "null" ]]; then
  echo "❌ No plain text email found containing 'orb-Monitored'"
  exit 1
fi

echo "$raw_plain" > /tmp/ep_raw_debug.txt

# Parse plain text table (tab-separated or space-aligned)
echo "$raw_plain" | awk '
  BEGIN { print "["; first = 1 }
  NR==1 { next } # Skip header
  NF >= 4 {
    if (!first) print ",";
    printf "  {\"ep_name\": \"%s\", \"port\": %s, \"type\": \"%s\", \"payment\": \"%s\"}", $1, $2, $3, $4;
    first = 0
  }
  END { print "\n]" }
' > "$OUT_FILE"

echo "✅ EP list saved to $OUT_FILE"

# ------------------------------------------------
# End of script
# ------------------------------------------------
echo "Done."

