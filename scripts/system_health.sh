#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="${SCRIPT_DIR}/health_log.txt"

CPU_WARN=90
MEM_WARN=85
DISK_WARN=80
CPU_CRIT=98
MEM_CRIT=95
DISK_CRIT=95
JSON_OUTPUT=false
ROTATE_BYTES=$((5 * 1024 * 1024))

usage() {
  cat <<'HELP'
Usage: system_health.sh [OPTIONS]

Monitor CPU, memory, disk, load average and top memory-consuming processes.

Options:
  --cpu PERCENT    CPU warning threshold (default: 90)
  --mem PERCENT    Memory warning threshold (default: 85)
  --disk PERCENT   Disk warning threshold (default: 80)
  --log PATH      Log file path
  --json           Also print a JSON report to stdout
  --help           Show this help

Exit codes:
  0  Healthy
  1  Warning threshold reached
  2  Critical threshold reached
HELP
}

valid_percent() {
  [[ "$1" =~ ^[0-9]+$ ]] && (( 10#$1 >= 1 && 10#$1 <= 100 ))
}

while (($#)); do
  case "$1" in
    --cpu|--mem|--disk|--log)
      if (($# < 2)); then
        echo "ERROR: $1 requires a value." >&2
        exit 2
      fi
      option="$1"
      value="$2"
      shift 2
      case "$option" in
        --cpu)
          valid_percent "$value" || { echo "Invalid CPU threshold." >&2; exit 2; }
          CPU_WARN=$((10#$value))
          ;;
        --mem)
          valid_percent "$value" || { echo "Invalid memory threshold." >&2; exit 2; }
          MEM_WARN=$((10#$value))
          ;;
        --disk)
          valid_percent "$value" || { echo "Invalid disk threshold." >&2; exit 2; }
          DISK_WARN=$((10#$value))
          ;;
        --log) LOG_FILE="$value" ;;
      esac
      ;;
    --json)
      JSON_OUTPUT=true
      shift
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

for command_name in awk df free ps sed date wc mv mkdir sleep; do
  command -v "$command_name" >/dev/null 2>&1 || {
    echo "ERROR: Required command not found: $command_name" >&2
    exit 2
  }
done

if [[ ! -r /proc/stat || ! -r /proc/loadavg ]]; then
  echo "ERROR: This script requires Linux /proc filesystem." >&2
  exit 2
fi

cpu_sample() {
  awk '/^cpu / {
    idle = $5 + $6
    total = 0
    for (i = 2; i <= NF; i++) total += $i
    print total, idle
    exit
  }' /proc/stat
}

read -r total1 idle1 < <(cpu_sample)
sleep 1
read -r total2 idle2 < <(cpu_sample)

cpu_usage="$(awk -v t1="$total1" -v i1="$idle1" \
  -v t2="$total2" -v i2="$idle2" 'BEGIN {
    dt=t2-t1; di=i2-i1
    if (dt <= 0) print "0.0"
    else printf "%.1f", 100*(dt-di)/dt
  }')"

memory_usage="$(free -b | awk '/^Mem:/ {
  if ($2 > 0) printf "%.1f", 100*$3/$2
  else print "0.0"
}')"

disk_usage="$(df -P | awk 'NR > 1 {
  gsub(/%/, "", $5)
  if (($5 + 0) > max) max = $5 + 0
} END { printf "%d", max }')"

load_average="$(awk '{print $1 " " $2 " " $3}' /proc/loadavg)"

top_processes="$(ps -eo pid,comm,%mem,rss --sort=-%mem | sed -n '1,6p')"

timestamp="$(date '+%Y-%m-%d %H:%M:%S')"
status=0
status_text="HEALTHY"
warnings=()

check_threshold() {
  local metric="$1" value="$2" warning="$3" critical="$4"

  if awk -v v="$value" -v t="$critical" 'BEGIN {exit !(v >= t)}'; then
    status=2
    warnings+=("${metric} critical: ${value}% (critical threshold: ${critical}%)")
  elif awk -v v="$value" -v t="$warning" 'BEGIN {exit !(v >= t)}'; then
    if (( status < 1 )); then status=1; fi
    warnings+=("${metric} warning: ${value}% (warning threshold: ${warning}%)")
  fi
}

check_threshold "CPU" "$cpu_usage" "$CPU_WARN" "$CPU_CRIT"
check_threshold "Memory" "$memory_usage" "$MEM_WARN" "$MEM_CRIT"
check_threshold "Disk" "$disk_usage" "$DISK_WARN" "$DISK_CRIT"

case "$status" in
  0) status_text="HEALTHY" ;;
  1) status_text="WARNING" ;;
  2) status_text="CRITICAL" ;;
esac

report="[$timestamp] [$status_text]
CPU usage: ${cpu_usage}%
Memory usage: ${memory_usage}%
Maximum mounted filesystem disk usage: ${disk_usage}%
Load average (1m 5m 15m): ${load_average}

Top 5 processes by memory:
${top_processes}"

if ((${#warnings[@]})); then
  report+=$'\n\nThreshold alerts:'
  for warning in "${warnings[@]}"; do
    report+=$'\n[WARNING] '
    report+="$warning"
  done
fi

mkdir -p "$(dirname -- "$LOG_FILE")"

if [[ -f "$LOG_FILE" ]] && (( $(wc -c < "$LOG_FILE") >= ROTATE_BYTES )); then
  mv -f -- "$LOG_FILE" "${LOG_FILE}.1"
fi

printf '%s\n\n' "$report" >> "$LOG_FILE"
printf '%s\n' "$report"

if [[ "$JSON_OUTPUT" == true ]]; then
  top_json="$(printf '%s' "$top_processes" | sed 's/\\/\\\\/g; s/"/\\"/g' | awk 'BEGIN {ORS=""} {if (NR>1) printf "\\n"; printf "%s", $0}')"
  printf '{"timestamp":"%s","status":"%s","cpu_percent":%s,"memory_percent":%s,"disk_percent":%s,"load_average":"%s","top_processes":"%s","exit_code":%s}\n' \
    "$timestamp" "$status_text" "$cpu_usage" "$memory_usage" \
    "$disk_usage" "$load_average" "$top_json" "$status"
fi

exit "$status"