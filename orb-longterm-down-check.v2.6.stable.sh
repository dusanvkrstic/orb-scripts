#!/bin/bash

# ------------------------------------------------------------
# Author: dusan@shekel.ai
# Name: Dusan Krstic
# Script: orb-longterm-down-check.sh
# Version: 2.6
# Description: Detects EPs that have been in Down/Offline state for more than 72 hours
# Decision is based on timestamp inside files, not mtime of files
# Includes DEBUG log to /tmp/orb_down_debug.log
# ------------------------------------------------------------

REPORT_DIR="$HOME/shekel_orb_workspace/02_Testing_QA_Validation/Reports_Longterm"
INPUT_DIR="$HOME/shekel_orb_workspace/Check_Up_Reports"
TODAY=$(date +%F)
NOW_EPOCH=$(date +%s)
CUTOFF_SECONDS=259200  # 72 hours
OUTPUT_FILE="$REPORT_DIR/longterm_down_report_$TODAY.csv"
DEBUG_LOG="/tmp/orb_down_debug.log"

# Clear debug log
echo "[DEBUG] Starting run at $(date)" > "$DEBUG_LOG"

echo -e "Tenant\tEndpoint\tStatus\tSince Date" > "$OUTPUT_FILE"

declare -A first_seen
declare -A original_key

FILES=$(find "$INPUT_DIR" -type f -name "ep_checkup_via_cooler_*.csv" | sort)

for file in $FILES; do
    tail -n +2 "$file" | while IFS=',' read -ra fields; do
        tenant="${fields[0]}"
        ep="${fields[1]}"
        status="${fields[3]}"
        timestamp="${fields[9]}"

        key="${tenant}|${ep}"
        safe_key=$(echo "$key" | sed "s/[^a-zA-Z0-9|_-]/_/g")

        ts_epoch=$(date -d "$timestamp" +%s 2>/dev/null)

        echo "[DEBUG] $tenant | $ep | $status | $timestamp → $ts_epoch" >> "$DEBUG_LOG"

        [[ "$status" == "OFFLINE" || "$status" == "Down" ]] || continue
        [[ "$ts_epoch" =~ ^[0-9]+$ ]] || continue

        # Filter right here based on age of status (not file mtime)
        delta=$((NOW_EPOCH - ts_epoch))
        if [ "$delta" -ge "$CUTOFF_SECONDS" ]; then
            if [ -z "${first_seen[$safe_key]}" ] || [ "$ts_epoch" -lt "${first_seen[$safe_key]}" ]; then
                first_seen[$safe_key]=$ts_epoch
                original_key[$safe_key]="$key"
            fi
        fi
    done
done

for safe_key in "${!first_seen[@]}"; do
    first_time=${first_seen[$safe_key]}
    key="${original_key[$safe_key]}"
    tenant=$(echo "$key" | cut -d'|' -f1)
    ep=$(echo "$key" | cut -d'|' -f2)
    since_date=$(date -d "@$first_time" +%d/%m/%Y)
    echo -e "$tenant\t$ep\tOffline\t$since_date" >> "$OUTPUT_FILE"
done

if [ "$(wc -l < "$OUTPUT_FILE")" -gt 1 ]; then
    BODY=$(tail -n +2 "$OUTPUT_FILE")
    SUBJECT="[ORB-Monitor] Longterm Down Report for $TODAY"
    MAIL_CMD="$HOME/shekel_orb_workspace/01_Development_Workspace/Scripts/orb-mail-send-report.sh"
    bash "$MAIL_CMD" "$OUTPUT_FILE" "$SUBJECT" "$BODY"
fi

echo "[OK] orb-longterm-down-check.sh v2.6 completed at $(date)"

