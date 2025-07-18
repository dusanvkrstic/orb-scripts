#!/bin/bash

# ------------------------------------------------
# ORB COMMAND SET v1.0
# Maintained by: dusan@shekel.ai
# ------------------------------------------------

echo "------------------------------------------------"
echo "ORB COMMAND SET v1.0"
echo "Maintained by: dusan@shekel.ai"
echo "------------------------------------------------"

echo "SYSTEM CORE:"
echo "orb-help           → Show this help overview"
echo "orb-sync-prod      → Pull config from OneDrive"
echo "orb-logs-push      → Push logs to OneDrive"
echo "orb-dry-sync       → Simulate sync without writes"
echo "orb-audit          → Full system audit"
echo "orb-backup-local   → Local .tar.gz snapshot"
echo "orb-git-status     → Git repo status"
echo "orb-go-to          → Jump to key locations"
echo ""

echo "MONITORED LIST MANAGEMENT:"
echo "orb-new-monitored   → Edit monitoring list manually (/tmp/orb_monitored_manual_input.txt)"
echo "orb-sync-monitored  → Convert monitoring list into orb_ep_list.json"
echo "orb-monitored       → Show current monitored EPs with tenant and port"
echo ""

echo "DIAGNOSTIC SHORTCUTS:"
echo "orb-monitored-ep-check → Check the status of monitored EP devices via Cooler server"
echo "diag-weight         → Tail latest WeightHealth entries"
echo "diag-nayax          → Find Nayax logs from shekel.log"
echo ""

echo "CLI QUALITY OF LIFE:"
echo "c                   → clear"
echo "h                   → history"
echo "..                  → cd .."
echo "...                 → cd ../.."
echo "ports               → list active ports"
echo "myip                → public IP of orb"
echo ""

echo "------------------------------------------------"
echo "Note: All scripts must live under:"
echo "~/shekel_orb_workspace/01_Development_Workspace/Scripts/"
echo "------------------------------------------------"

