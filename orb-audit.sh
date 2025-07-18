#!/bin/bash

# ------------------------------------------------
# Author: dusan@shekel.ai
# Name: Dusan Krstic
# Script: orb-audit.sh
# Version: 0.2
# Last Updated: 2025-07-13
# Purpose: Full audit of Orb environment – structure, scripts, aliases, config
# ------------------------------------------------

WORKSPACE=~/shekel_orb_workspace
SCRIPT_PATH="$WORKSPACE/01_Development_Workspace/Scripts"
ALIASES_FILE=~/.bash_aliases
FAIL_COUNT=0

REQUIRED_DIRS=(
  "$WORKSPACE/01_Development_Workspace/Scripts"
  "$WORKSPACE/01_Development_Workspace/Tools"
  "$WORKSPACE/01_Development_Workspace/Backups"
  "$WORKSPACE/02_Testing_QA_Validation/QA_EP_Snapshots"
  "$WORKSPACE/02_Testing_QA_Validation/Reports"
  "$WORKSPACE/03_Documentation_Knowledgebase/README"
  "$WORKSPACE/03_Documentation_Knowledgebase/Specs"
  "$WORKSPACE/03_Documentation_Knowledgebase/Logs_Archived"
  "$WORKSPACE/04_Approvals_Reviews_Communication/Reviews"
  "$WORKSPACE/99_Local_Runtime/Logs"
  "$WORKSPACE/99_Local_Runtime/Temp"
  "$WORKSPACE/99_Local_Runtime/Cron_History"
  "$WORKSPACE/99_Local_Runtime/Status_Snapshots"
)

REQUIRED_SCRIPTS=(
  "orb-help.sh"
  "orb-audit.sh"
  "orb-sync-prod.sh"
  "orb-logs-push.sh"
  "orb-dry-sync.sh"
  "orb-backup-local.sh"
  "orb-git-status.sh"
)

EXPECTED_ALIASES=(
  "orb-help"
  "orb-audit"
  "orb-sync-prod"
  "orb-logs-push"
  "orb-dry-sync"
  "orb-backup-local"
  "orb-git-status"
  "orb-new-monitored"
  "orb-sync-monitored"
  "orb-monitored"
)

echo "------------------------------------------------"
echo "ORB AUDIT REPORT"
echo "Generated: $(date)"
echo "------------------------------------------------"

# Subsystem: Directory Structure
echo "Checking required directories:"
for dir in "${REQUIRED_DIRS[@]}"; do
  if [ -d "$dir" ]; then
    echo "PASS: $dir"
  else
    echo "FAIL: $dir missing"
    ((FAIL_COUNT++))
  fi
done

echo "------------------------------------------------"
# Subsystem: Script Health
echo "Checking script files and permissions:"
for script in "${REQUIRED_SCRIPTS[@]}"; do
  full_path="$SCRIPT_PATH/$script"
  if [ -f "$full_path" ] && [ -x "$full_path" ]; then
    echo "PASS: $script present and executable"
  elif [ -f "$full_path" ]; then
    echo "FAIL: $script present but not executable"
    ((FAIL_COUNT++))
  else
    echo "FAIL: $script missing"
    ((FAIL_COUNT++))
  fi
done

echo "------------------------------------------------"
# Subsystem: Aliases
echo "Checking alias definitions in $ALIASES_FILE"
for alias in "${EXPECTED_ALIASES[@]}"; do
  if grep -q "alias $alias=" "$ALIASES_FILE"; then
    echo "PASS: $alias alias defined"
  else
    echo "FAIL: $alias alias missing"
    ((FAIL_COUNT++))
  fi
done

echo "------------------------------------------------"
# Subsystem: SSH Key
echo "Checking SSH key:"
if [ -f "$HOME/.ssh/id_rsa" ]; then
  echo "PASS: SSH key present at ~/.ssh/id_rsa"
else
  echo "FAIL: SSH key missing"
  ((FAIL_COUNT++))
fi

echo "------------------------------------------------"
# Subsystem: Monitored JSON Health
echo "📦 MONITORED JSON HEALTH CHECK"
MONITORED_JSON="$HOME/.orb_data/orb_ep_list.json"
if [ -f "$MONITORED_JSON" ]; then
  if jq empty "$MONITORED_JSON" >/dev/null 2>&1; then
    count=$(jq length "$MONITORED_JSON")
    echo "PASS: orb_ep_list.json is valid"
    echo "INFO: Total EPs in list: $count"

    modified=$(stat -c %Y "$MONITORED_JSON")
    now=$(date +%s)
    diff=$(( (now - modified) / 3600 ))

    echo "INFO: Last modified: $(date -d @$modified '+%Y-%m-%d %H:%M:%S') ($diff hours ago)"

    if [ "$diff" -gt 48 ]; then
      echo "WARN: orb_ep_list.json is older than 48 hours!"
      ((FAIL_COUNT++))
    fi
  else
    echo "FAIL: orb_ep_list.json is corrupted"
    ((FAIL_COUNT++))
  fi
else
  echo "FAIL: orb_ep_list.json not found"
  ((FAIL_COUNT++))
fi

echo "------------------------------------------------"
# Subsystem: Cron Monitoring
echo "Checking for orb-related cronjobs:"
if crontab -l 2>/dev/null | grep -qi 'orb'; then
  echo "PASS: Orb-related cronjobs detected"
else
  echo "INFO: No orb-related cronjobs found (expected if not configured)"
fi

echo "------------------------------------------------"
echo "ORB AUDIT COMPLETE"
if [ "$FAIL_COUNT" -eq 0 ]; then
  echo "✅ STATUS: All subsystems PASS"
else
  echo "⚠️  STATUS: $FAIL_COUNT subsystem checks FAILED"
fi
echo "------------------------------------------------"

