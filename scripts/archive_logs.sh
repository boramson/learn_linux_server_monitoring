#!/usr/bin/env bash

set -u

LOG_DIR="${AGENT_LOG_DIR:-/var/log/agent-app}"
ARCHIVE_DIR="/var/log/monitor/agent-app/archive"
TODAY=$(date '+%Y%m%d%H%M%S')

if [ ! -d "$LOG_DIR" ]; then
    echo "[WARNING] log directory not found: $LOG_DIR"
    exit 0
fi

if ! mkdir -p "$ARCHIVE_DIR" 2>/dev/null; then
    echo "[ERROR] cannot create archive directory: $ARCHIVE_DIR"
    exit 1
fi

if [ ! -w "$ARCHIVE_DIR" ]; then
    echo "[ERROR] archive directory is not writable: $ARCHIVE_DIR"
    exit 1
fi

mapfile -t OLD_LOG_FILES < <(find "$LOG_DIR" -maxdepth 1 -type f -name "*.log" -mtime +6)

if [ "${#OLD_LOG_FILES[@]}" -eq 0 ]; then
    echo "[INFO] no log files older than 7 days"
fi

for log_file in "${OLD_LOG_FILES[@]}"; do
    base_name=$(basename "$log_file")
    archive_file="$ARCHIVE_DIR/${base_name}.${TODAY}.gz"

    if gzip -c "$log_file" > "$archive_file"; then
        rm -f "$log_file"
        echo "[OK] archived: $log_file -> $archive_file"
    else
        echo "[WARNING] failed to archive: $log_file"
        rm -f "$archive_file"
    fi
done

mapfile -t OLD_ARCHIVE_FILES < <(find "$ARCHIVE_DIR" -maxdepth 1 -type f -name "*.gz" -mtime +29)

if [ "${#OLD_ARCHIVE_FILES[@]}" -eq 0 ]; then
    echo "[INFO] no archive files older than 30 days"
else
    for archive_file in "${OLD_ARCHIVE_FILES[@]}"; do
        rm -f "$archive_file"
        echo "[OK] deleted old archive: $archive_file"
    done
fi
