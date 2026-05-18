#!/usr/bin/env bash

set -u

LOG_FILE="${AGENT_LOG_DIR:-/var/log/agent-app}/monitor.log"
START_TIME="${1:-}"
END_TIME="${2:-}"

if [ ! -f "$LOG_FILE" ]; then
    echo "[WARNING] log file not found: $LOG_FILE"
    exit 0
fi

if [ -n "$START_TIME" ] && [ -z "$END_TIME" ]; then
    echo "[ERROR] END_TIME is required when START_TIME is provided"
    echo "Usage: $0 \"YYYY-MM-DD HH:MM:SS\" \"YYYY-MM-DD HH:MM:SS\""
    exit 1
fi

if [ -z "$START_TIME" ] && [ -n "$END_TIME" ]; then
    echo "[ERROR] START_TIME is required when END_TIME is provided"
    echo "Usage: $0 \"YYYY-MM-DD HH:MM:SS\" \"YYYY-MM-DD HH:MM:SS\""
    exit 1
fi

awk -v start="$START_TIME" -v end="$END_TIME" '
    function clean_percent(value) {
        gsub(/[^0-9.]/, "", value)
        return value + 0
    }

    function update_stats(name, value) {
        count[name]++
        sum[name] += value

        if (count[name] == 1 || value > max[name]) {
            max[name] = value
        }

        if (count[name] == 1 || value < min[name]) {
            min[name] = value
        }
    }

    {
        log_time = substr($0, 2, 19)

        if (start != "" && log_time < start) {
            next
        }

        if (end != "" && log_time > end) {
            next
        }

        cpu = ""
        mem = ""
        disk = ""

        for (i = 1; i <= NF; i++) {
            if ($i ~ /^CPU:/) {
                cpu = clean_percent($i)
            }

            if ($i ~ /^MEM:/) {
                mem = clean_percent($i)
            }

            if ($i ~ /^DISK_USED:/) {
                disk = clean_percent($i)
            }
        }

        if (cpu == "" || mem == "" || disk == "") {
            next
        }

        update_stats("CPU", cpu)
        update_stats("MEM", mem)
        update_stats("DISK", disk)
    }

    END {
        if (count["CPU"] == 0) {
            print "[WARNING] no matching log data"
            exit 0
        }

        print "====== MONITOR SUMMARY REPORT ======"

        if (start != "" && end != "") {
            print "Range : " start " ~ " end
        } else {
            print "Range : all logs"
        }

        printf "Samples : %d\n", count["CPU"]
        printf "CPU  avg: %.1f%% max: %.1f%% min: %.1f%%\n", sum["CPU"] / count["CPU"], max["CPU"], min["CPU"]
        printf "MEM  avg: %.1f%% max: %.1f%% min: %.1f%%\n", sum["MEM"] / count["MEM"], max["MEM"], min["MEM"]
        printf "DISK avg: %.1f%% max: %.1f%% min: %.1f%%\n", sum["DISK"] / count["DISK"], max["DISK"], min["DISK"]
    }
' "$LOG_FILE"
