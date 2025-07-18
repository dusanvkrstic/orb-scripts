#!/bin/bash

# ------------------------------------------------------------
# Author: dusan@shekel.ai
# Name: Dusan Krstic
# Script: orb-monitored-down-via-cooler.sh
# Version: 1.3.3
# Description: Diagnoses all EPs via cooler.shekelbrainweighmc.com.
# Protocol: Maya Code
# ------------------------------------------------------------

json_file="$HOME/.orb_data/orb_ep_list.json"
timestamp=$(date '+%Y-%m-%d_%H%M')
output_dir="$HOME/shekel_orb_workspace/Check_Up_Reports"
mkdir -p "$output_dir"
output_csv="$output_dir/ep_checkup_via_cooler_${timestamp}.csv"
temp_sorted_csv="$output_csv.sorted"
cooler_host="cooler.shekelbrainweighmc.com"
cooler_user="dusan"
cooler_ssh_cmd="ssh -i ~/.ssh/id_rsa -o ConnectTimeout=10 -o BatchMode=yes $cooler_user@$cooler_host"

echo "Tenant,EP Name,Port,Status,Issues,Uptime,Last Reboot,Unexplained Restart,MDB Health,Timestamp" > "$output_csv"

readarray -t ep_list < <(jq -c '.[]' "$json_file")
for line in "${ep_list[@]}"; do
  ep_name=$(echo "$line" | jq -r '.ep_name')
  ssh_port=$(echo "$line" | jq -r '.ssh_port')
  tenant=$(echo "$ep_name" | cut -d'-' -f1)
  timestamp_now=$(date '+%Y-%m-%d %H:%M:%S')

  [[ -z "$ep_name" || "$ep_name" == "null" ]] && continue
  echo -e "[\033[1;36mCHECKING\033[0m] $ep_name on Cooler Port $ssh_port"

  diag_out=$(timeout 20s $cooler_ssh_cmd "sshpass -p 'Firefly' ssh -o PubkeyAuthentication=no -o ConnectTimeout=8 -o StrictHostKeyChecking=no -p $ssh_port dev@localhost 'java -jar /home/flexicore/tools/local-diagnostic-tool-1.1.12.jar'" 2>/dev/null)
  exit_code=$?

  diag_out=$(echo "$diag_out" | sed '/^\s*$/d')
  echo "$diag_out" > "/tmp/diag_debug_$ep_name.txt"

  if [[ $exit_code -ne 0 || -z "$diag_out" ]]; then
    echo -e "[\033[1;34mOFFLINE\033[0m] $ep_name (SSH failure or no output)"
    echo "$tenant,$ep_name,$ssh_port,OFFLINE,\"SSH failed or no response\",,,,,$timestamp_now" >> "$output_csv"
    continue
  fi

  total_health=$(echo "$diag_out" | grep -m1 "TOTAL Health status" | awk '{print $NF}')
  uptime_str=$(timeout 8s $cooler_ssh_cmd "sshpass -p 'Firefly' ssh -o PubkeyAuthentication=no -o ConnectTimeout=5 -o StrictHostKeyChecking=no -p $ssh_port dev@localhost 'uptime -p'" 2>/dev/null | xargs)
  last_reboot=$(timeout 8s $cooler_ssh_cmd "sshpass -p 'Firefly' ssh -o PubkeyAuthentication=no -o ConnectTimeout=5 -o StrictHostKeyChecking=no -p $ssh_port dev@localhost 'who -b'" 2>/dev/null | awk '{print $3 " " $4}')
  bootstatus=$(timeout 8s $cooler_ssh_cmd "sshpass -p 'Firefly' ssh -o PubkeyAuthentication=no -o ConnectTimeout=5 -o StrictHostKeyChecking=no -p $ssh_port dev@localhost 'cat /var/log/bootstatus.log'" 2>/dev/null | grep -Ei 'dirty|power_loss|clean' | head -1)

  unexplained=""
  [[ -n "$bootstatus" && "$bootstatus" != *"clean"* ]] && unexplained="YES ($bootstatus) @ $last_reboot"
  mdb_health="OK"

  if [[ "$total_health" == "UP" ]]; then
    echo -e "[\033[1;32mUP\033[0m] $ep_name"
    echo "$tenant,$ep_name,$ssh_port,UP,,\"$uptime_str\",\"$last_reboot\",\"$unexplained\",\"$mdb_health\",$timestamp_now" >> "$output_csv"
    continue
  fi

  echo -e "[\033[1;31mDOWN\033[0m] $ep_name"
  issues=()
  while IFS= read -r health_line; do
    health_name=$(echo "$health_line" | awk -F'Health Check: ' '{print $2}' | cut -d':' -f1)
    status=$(echo "$health_line" | grep -o ' : DOWN')
    if [[ -n "$status" ]]; then
      if [[ "$health_name" == "LockHealth" ]]; then
        op_status=$(echo "$health_line" | grep -o 'OperationStatus=[0-9]*' | cut -d= -f2)
        issues+=("LockHealth (Status $op_status)")
      else
        issues+=("$health_name")
      fi
    fi
  done < <(echo "$diag_out" | grep "Health Check:")

  if echo "$diag_out" | grep -q "Health Check: WeightHealth : DOWN"; then
    shelves=$(echo "$diag_out" | grep -oP 'ordinal=\K[0-9]+' | sort -n | uniq | paste -sd "," -)
    [[ -n "$shelves" ]] && issues+=("WeightHealth (Shelf(s): $shelves)")
  fi

  joined_issues=$(IFS=","; echo "${issues[*]}")
  echo "$tenant,$ep_name,$ssh_port,DOWN,\"$joined_issues\",\"$uptime_str\",\"$last_reboot\",\"$unexplained\",\"$mdb_health\",$timestamp_now" >> "$output_csv"
done

{
  head -n 1 "$output_csv"
  grep ',DOWN,' "$output_csv"
  grep ',OFFLINE,' "$output_csv"
  grep ',UP,' "$output_csv"
} > "$temp_sorted_csv"

mv "$temp_sorted_csv" "$output_csv"

echo "------------------------------------------------"
echo -e "\033[1;31mDOWN:\033[0m"
grep ',DOWN,' "$output_csv" | cut -d',' -f2
echo "------------------------------------------------"
echo -e "\033[1;34mOFFLINE:\033[0m"
grep ',OFFLINE,' "$output_csv" | cut -d',' -f2
echo "------------------------------------------------"
echo -e "\033[1;32mUP:\033[0m"
grep ',UP,' "$output_csv" | cut -d',' -f2
echo "------------------------------------------------"
echo "orb-monitored-down-via-cooler.sh complete → Output: $output_csv"
echo "------------------------------------------------"

