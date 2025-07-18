#!/bin/bash

# ------------------------------------------------
# Author: dusan@shekel.ai
# Name: Dusan Krstic
# Script: orb-go-to.sh
# Purpose: Connect to EP by partial name or port, via cooler.shekelbrainweighmc.com using sshpass
# ------------------------------------------------

EP_JSON="$HOME/.orb_data/orb_ep_list.json"
NICK_DB="$HOME/.orb_nicknames.json"
COOLER_HOST="cooler.shekelbrainweighmc.com"
COOLER_USER="dusan"
COOLER_PASS="Firefly"

# Requirements check
command -v jq >/dev/null 2>&1 || { echo "jq is required. Install it and try again."; exit 1; }
command -v sshpass >/dev/null 2>&1 || { echo "sshpass is required. Install it and try again."; exit 1; }

# Ensure args exist
if [ -z "$1" ]; then
  echo "Usage: orb-go-to <keyword|port>"
  exit 1
fi

QUERY=$(echo "$1" | tr '[:upper:]' '[:lower:]')

# Check nicknames first
if [ -f "$NICK_DB" ]; then
  PORT=$(jq -r --arg q "$QUERY" 'to_entries[] | select(.key == $q) | .value' "$NICK_DB")
fi

# If not found in nicknames, search full list
if [ -z "$PORT" ]; then
  MATCHES=$(jq -r --arg q "$QUERY" '[.[] | select((.["EP Name"] | ascii_downcase | test($q)))][0]' "$EP_JSON")

  if [ "$MATCHES" = "null" ]; then
    echo "No EP matched keyword: $QUERY"
    exit 1
  fi

  EP_NAME=$(echo "$MATCHES" | jq -r '."EP Name"')
  PORT=$(echo "$MATCHES" | jq -r '.Port')

  echo "Did you mean: $EP_NAME on port $PORT? [y/n]"
  read -r CONFIRM
  if [ "$CONFIRM" != "y" ]; then
    echo "Cancelled."
    exit 0
  fi

  # Learn nickname
  mkdir -p "$(dirname "$NICK_DB")"
  if [ ! -f "$NICK_DB" ]; then echo "{}" > "$NICK_DB"; fi
  jq --arg key "$QUERY" --arg value "$PORT" '. + {($key): $value}' "$NICK_DB" > "$NICK_DB.tmp" && mv "$NICK_DB.tmp" "$NICK_DB"
fi

# Execute SSH
echo "Connecting to EP on port $PORT..."
sshpass -p "$COOLER_PASS" ssh -o StrictHostKeyChecking=no -J "$COOLER_USER@$COOLER_HOST" "dev@localhost" -p "$PORT"

