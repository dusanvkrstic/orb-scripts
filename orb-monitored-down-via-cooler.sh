#!/bin/bash

# ------------------------------------------------------------
# Author: dusan@shekel.ai
# Name: Dusan Krstic
# Script: orb-monitored-down-via-cooler.sh
# Version: 1.4.0
# Description: Diagnoses all EPs via cooler.shekelbrainweighmc.com.
# ------------------------------------------------------------

json_file="$HOME/.orb_data/orb_ep_list.json"
start_time=$(date '+%Y-%m-%d %H:%M:%S')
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

checked=0
for line in "${ep_list[@]}"; do
  ((checked++))
  ep_name=$(echo "$line" | jq -r '.ep_name')
  ssh_port=$(echo "$line" | jq -r '.ssh_port')
  tenant=$(echo "$line" | jq -r '.tenant')
  timestamp_now=$(date '+%Y-%m-%d %H:%M:%S')

  [[ -z "$ep_name" || "$ep_name" == "null" ]] && continue
  echo -e "[\033[1;36mCHECKING\033[0m] $ep_name (Tenant: $tenant) on Cooler Port $ssh_port"

  diag_out=$(timeout 20s $cooler_ssh_cmd "sshpass -p 'Firefly' ssh -o PubkeyAuthentication=no -o ConnectTimeout=8 -o StrictHostKeyChecking=no -p $ssh_port dev@localhost 'java -jar /home/flexicore/tools/local-diagnostic-tool-1.1.12.jar'" 2>/dev/null)
  exit_code=$?

  diag_out=$(echo "$diag_out" | sed '/^\s*$/d')
  echo "$diag_out" > "/tmp/diag_debug_$ep_name.txt"

  if [[ $exit_code -ne 0 || -z "$diag_out" ]]; then
    echo -e "[\033[1;34mOFFLINE\033[0m] $ep_name (Tenant: $tenant)"
    echo "$tenant,$ep_name,$ssh_port,OFFLINE,\"SSH failed or no response\",,,,,$timestamp_now" >> "$output_csv"
    continue
  fi

  total_health=$(echo "$diag_out" | grep -m1 "TOTAL Health status" | awk '{print $NF}')
  uptime_str=$(timeout 8s $cooler_ssh_cmd "sshpass -p 'Firefly' ssh -o PubkeyAuthentication=no -o ConnectTimeout=5 -o StrictHostKeyChecking=no -p $ssh_port dev@localhost 'uptime -p'" 2>/dev/null | xargs)
  last_reboot=$(timeout 8s $cooler_ssh_cmd "sshpass -p 'Firefly' ssh -o PubkeyAuthentication=no -o ConnectTimeout=5 -o StrictHostKeyChecking=no -p $ssh_port dev@localhost 'who -b'" 2>/dev/null | awk '{print $3 " " $4}')

  unexplained=$(timeout 10s $cooler_ssh_cmd "sshpass -p 'Firefly' ssh -o PubkeyAuthentication=no -o StrictHostKeyChecking=no -p $ssh_port dev@localhost '
    EP_ID=\$(grep -a flexicore.iot.id /home/flexicore/config/application.properties | cut -d \"=\" -f2)
    EP_PORT=\$(grep -a localhost /etc/systemd/system/auto-ssh.service | sed \"s/.*R \(.*\):localhost.*/\1/\")
    last -x -F | awk -v EP_ID=\"\$EP_ID\" -v EP_PORT=\"\$EP_PORT\" '\''{ lines[NR] = \$0; }
      END {
        for (i = 1; i <= NR; i++) {
          if (lines[i] ~ /^reboot/) {
            split(lines[i], f, /[[:space:]]+/);
            weekday = f[5]; month = f[6]; day = f[7]; time = f[8]; year = f[9];
            ts_raw = month \" \" day \" \" year \" \" time;
            if (i < NR && lines[i+1] ~ /^shutdown/) {
              status = \"clean\"; cause = \"\";
            } else {
              cause = \"dirty\"; status = \"\";
            }
            print EP_ID \",\" EP_PORT \",\" ts_raw \",\" status \",\" cause;
            exit;
          }
        }
      }'\'' | while IFS=',' read epid epport ts_raw status cause; do
        if [ \"\$status\" = \"\" ]; then
          cause=\$(journalctl --since \"\$ts_raw\" -p 0..2 2>/dev/null | \
            grep -qi \"panic\" && echo \"kernel_panic\" || \
            grep -qi \"watchdog\" && echo \"watchdog_reset\" || \
            grep -qiE \"critical temperature|thermal shutdown|thermal trip\" && echo \"thermal_shutdown\" || \
            grep -qiE \"Out of memory|OOM killed\" && echo \"oom_kill\" || \
            echo \"power_loss\")
          status=\"dirty\"
        else
          cause=\"\"
        fi
        formatted=\$(date -d \"\$ts_raw\" \"+%A,%H:%M:%S\")
        echo \"\$formatted,\$status,\$cause\"
      done'" 2>/dev/null)

  [[ -z "$unexplained" ]] && unexplained="N/A"
  mdb_health="OK"

  if [[ "$total_health" == "UP" ]]; then
    echo -e "[\033[1;32mUP\033[0m] $ep_name (Tenant: $tenant)"
    echo "$tenant,$ep_name,$ssh_port,UP,,\"$uptime_str\",\"$last_reboot\",\"$unexplained\",\"$mdb_health\",$timestamp_now" >> "$output_csv"
    continue
  fi

  echo -e "[\033[1;31mDOWN\033[0m] $ep_name (Tenant: $tenant)"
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

end_time=$(date '+%Y-%m-%d %H:%M:%S')
down_count=$(grep -c ',DOWN,' "$output_csv")
off_count=$(grep -c ',OFFLINE,' "$output_csv")
up_count=$(grep -c ',UP,' "$output_csv")

echo "------------------------------------------------"
echo -e "\033[1;36mProtocol Maya Summary\033[0m"
echo "Started:   $start_time"
echo "Finished:  $end_time"
echo "Checked:   $checked EPs"
echo "------------------------------------------------"
echo -e "\033[1;31mDOWN ($down_count):\033[0m"
grep ',DOWN,' "$output_csv" | cut -d',' -f2
echo "------------------------------------------------"
echo -e "\033[1;34mOFFLINE ($off_count):\033[0m"
grep ',OFFLINE,' "$output_csv" | cut -d',' -f2
echo "------------------------------------------------"
echo -e "\033[1;32mUP ($up_count):\033[0m"
grep ',UP,' "$output_csv" | cut -d',' -f2
echo "------------------------------------------------"
echo "orb-monitored-down-via-cooler.sh complete → Output: $output_csv"

echo "[INFO] Uploading report to OneDrive..."
rclone copy "$output_csv" shekel_onedrive:ORB-Reports/ \
  --log-file="$HOME/.orb_logs/rclone_upload_$(date +%Y%m%d_%H%M%S).log" \
  --log-level=INFO

echo "[INFO] Sending email with report..."
bash "$HOME/shekel_orb_workspace/01_Development_Workspace/Scripts/orb-mail-send-report.sh" "$output_csv"

echo "------------------------------------------------"
echo "orb-monitored-down-via-cooler.sh fully complete."

