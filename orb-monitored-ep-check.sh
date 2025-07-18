#!/bin/bash
# Author: dusan@shekel.ai
# Name: Dusan Krstic

echo "------------------------------------------------"
echo "ORB → EP Check via Cooler Server"
echo "Generated: $(date)"
echo "------------------------------------------------"

KEY_PATH="/home/orb/.ssh/id_rsa"
EP_LIST="$HOME/.orb_data/orb_ep_list.json"
CSV_LOG="$HOME/orb_status_log.csv"

> "$CSV_LOG"
echo "EP_NAME,STATUS,DETAILS" >> "$CSV_LOG"

# Loop through EPs
jq -r '.[] | "\(.ep_name)|\(.ssh_port)"' "$EP_LIST" | while IFS='|' read -r EP_NAME PORT; do
  echo -n "$EP_NAME (port $PORT): "
  OUTPUT=$(ssh -i "$KEY_PATH" -o ConnectTimeout=7 dusan@cooler.shekelbrainweighmc.com \
    "sshpass -p 'Firefly' ssh -o ConnectTimeout=5 -o StrictHostKeyChecking=no dev@localhost -p $PORT uptime" 2>&1)

  EXIT_CODE=$?
  if [[ $EXIT_CODE -eq 0 ]]; then
    echo -e "\e[32mUP\e[0m"
    echo "$EP_NAME,UP,$(echo "$OUTPUT" | tr -d '\n')" >> "$CSV_LOG"
  elif echo "$OUTPUT" | grep -qi "permission denied"; then
    echo -e "\e[31mDOWN (AUTH FAIL)\e[0m"
    echo "$EP_NAME,DOWN,AUTH FAIL" >> "$CSV_LOG"
  else
    echo -e "\e[33mOFFLINE\e[0m"
    echo "$EP_NAME,OFFLINE,$(echo "$OUTPUT" | tr -d '\n')" >> "$CSV_LOG"
  fi
done

echo "------------------------------------------------"
echo "Final CSV log saved at: $CSV_LOG"
echo "orb-monitored-ep-check complete."

