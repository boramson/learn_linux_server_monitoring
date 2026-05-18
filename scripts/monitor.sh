#!/usr/bin/env bash

set -u

APP_NAME="agent-app"
APP_PORT="${AGENT_PORT:-15034}"
LOG_DIR="${AGENT_LOG_DIR:-/var/log/agent-app}"
LOG_FILE="$LOG_DIR/monitor.log"
MAX_LOG_SIZE=$((10 * 1024 * 1024))
MAX_LOG_FILES=10

print_line() {
    echo "$1"
}

rotate_log_if_needed() {
    if [ ! -f "$LOG_FILE" ]; then
        return 0
    fi

    local size
    size=$(stat -c %s "$LOG_FILE")

    if [ "$size" -lt "$MAX_LOG_SIZE" ]; then
        return 0
    fi

    local i
    i=$((MAX_LOG_FILES - 1))

    while [ "$i" -ge 1 ]; do
        if [ -f "$LOG_FILE.$i" ]; then
            mv "$LOG_FILE.$i" "$LOG_FILE.$((i + 1))"
        fi
        i=$((i - 1))
    done

    mv "$LOG_FILE" "$LOG_FILE.1"
    touch "$LOG_FILE"
}

find_app_pid() {
    pgrep -f "$APP_NAME" | head -n 1
}

check_firewall() {
    if command -v ufw >/dev/null 2>&1; then
        if ufw status 2>/dev/null | grep -q "Status: active"; then
            print_line "Firewall UFW... [OK]"
        else
            print_line "Firewall UFW... [WARNING] inactive"
        fi
        return 0
    fi

    if command -v firewall-cmd >/dev/null 2>&1; then
        if firewall-cmd --state 2>/dev/null | grep -q "running"; then
            print_line "Firewall firewalld... [OK]"
        else
            print_line "Firewall firewalld... [WARNING] inactive"
        fi
        return 0
    fi

    print_line "Firewall... [WARNING] ufw/firewalld not found"
}

get_cpu_usage() {
    top -bn1 | awk -F',' '/Cpu/ {
        idle=$4
        gsub(/[^0-9.]/, "", idle)
        printf "%.1f", 100 - idle
    }'
}

get_mem_usage() {
    free | awk '/Mem:/ {
        printf "%.1f", ($3 / $2) * 100
    }'
}

get_disk_usage() {
    df / | awk 'NR==2 {
        gsub(/%/, "", $5)
        print $5
    }'
}

warn_if_high() {
    local name="$1"
    local value="$2"
    local limit="$3"

    if awk "BEGIN { exit !($value > $limit) }"; then
        print_line "[WARNING] $name usage is high: $value%"
    fi
}

mkdir -p "$LOG_DIR"

PID=$(find_app_pid)

print_line "====== SYSTEM MONITOR RESULT ======"
print_line ""
print_line "[HEALTH CHECK]"

if [ -z "$PID" ]; then
    print_line "Checking process '$APP_NAME'... [FAIL]"
    exit 1
fi

print_line "Checking process '$APP_NAME'... [OK] (PID: $PID)"

if ss -tuln | awk '{print $5}' | grep -q ":$APP_PORT$"; then
    print_line "Checking port $APP_PORT... [OK]"
else
    print_line "Checking port $APP_PORT... [FAIL]"
    exit 1
fi

check_firewall

CPU_USAGE=$(get_cpu_usage)
MEM_USAGE=$(get_mem_usage)
DISK_USED=$(get_disk_usage)

print_line ""
print_line "[RESOURCE MONITORING]"
print_line "CPU Usage : $CPU_USAGE%"
print_line "MEM Usage : $MEM_USAGE%"
print_line "DISK Used : $DISK_USED%"

warn_if_high "CPU" "$CPU_USAGE" 20
warn_if_high "MEM" "$MEM_USAGE" 10
warn_if_high "DISK" "$DISK_USED" 80

rotate_log_if_needed

NOW=$(date '+%Y-%m-%d %H:%M:%S')
echo "[$NOW] PID:$PID CPU:$CPU_USAGE% MEM:$MEM_USAGE% DISK_USED:$DISK_USED%" >> "$LOG_FILE"
