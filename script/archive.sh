#!/bin/bash
# archive.sh - 시간 기반 로그 보존 정책 (보너스 2)
# - 7일 경과 .log 파일 → 압축 후 아카이브 이동
# - 30일 경과 아카이브(.gz) → 삭제

LOG_DIR="${AGENT_LOG_DIR:-/var/log/agent-app}"
ARCHIVE_DIR="/var/log/monitor/agent-app/archive"

COMPRESS_DAYS=7
DELETE_DAYS=30

RC=0

echo "====== LOG ARCHIVE & CLEANUP ======"
echo "[$(date '+%Y-%m-%d %H:%M:%S')] Starting log archival..."

# ──────────────────────────────────────────
# 아카이브 디렉토리 존재 확인
# ──────────────────────────────────────────
if [ ! -d "$ARCHIVE_DIR" ]; then
    mkdir -p "$ARCHIVE_DIR" 2>/dev/null
    if [ $? -ne 0 ]; then
        echo "[ERROR] Cannot create archive directory: ${ARCHIVE_DIR}"
        echo "        (권한이 없으면 sudo mkdir -p ${ARCHIVE_DIR} 후 재실행)"
        exit 1
    fi
    echo "[INFO] Archive directory created: ${ARCHIVE_DIR}"
fi

# ──────────────────────────────────────────
# STEP 1: 7일 경과 .log 파일 압축 후 이동
# ──────────────────────────────────────────
echo ""
echo "[STEP 1] Compressing logs older than ${COMPRESS_DAYS} days..."

OLD_LOGS=$(find "$LOG_DIR" -maxdepth 1 -name "*.log" -mtime +${COMPRESS_DAYS} 2>/dev/null)

if [ -z "$OLD_LOGS" ]; then
    echo "  [INFO] No log files older than ${COMPRESS_DAYS} days found."
else
    COMPRESS_COUNT=0
    COMPRESS_FAIL=0

    while IFS= read -r log_file; do
        base=$(basename "$log_file")
        gz_path="${ARCHIVE_DIR}/${base}.gz"

        gzip -c "$log_file" > "$gz_path" 2>/dev/null
        if [ $? -eq 0 ]; then
            rm -f "$log_file"
            echo "  [OK] Compressed and archived: ${base} → ${gz_path}"
            COMPRESS_COUNT=$((COMPRESS_COUNT + 1))
        else
            echo "  [ERROR] Failed to compress: ${log_file}"
            COMPRESS_FAIL=$((COMPRESS_FAIL + 1))
            RC=1
        fi
    done <<< "$OLD_LOGS"

    echo "  Compressed: ${COMPRESS_COUNT} file(s), Failed: ${COMPRESS_FAIL} file(s)"
fi

# ──────────────────────────────────────────
# STEP 2: 30일 경과 .gz 아카이브 삭제
# ──────────────────────────────────────────
echo ""
echo "[STEP 2] Deleting archives older than ${DELETE_DAYS} days..."

OLD_GZ=$(find "$ARCHIVE_DIR" -maxdepth 1 -name "*.gz" -mtime +${DELETE_DAYS} 2>/dev/null)

if [ -z "$OLD_GZ" ]; then
    echo "  [INFO] No archive files older than ${DELETE_DAYS} days found."
else
    DELETE_COUNT=0
    DELETE_FAIL=0

    while IFS= read -r gz_file; do
        rm -f "$gz_file" 2>/dev/null
        if [ $? -eq 0 ]; then
            echo "  [OK] Deleted: $(basename "$gz_file")"
            DELETE_COUNT=$((DELETE_COUNT + 1))
        else
            echo "  [ERROR] Failed to delete: ${gz_file}"
            DELETE_FAIL=$((DELETE_FAIL + 1))
            RC=1
        fi
    done <<< "$OLD_GZ"

    echo "  Deleted: ${DELETE_COUNT} file(s), Failed: ${DELETE_FAIL} file(s)"
fi

# ──────────────────────────────────────────
# 완료
# ──────────────────────────────────────────
echo ""
echo "[$(date '+%Y-%m-%d %H:%M:%S')] Archive completed."
echo "======================================"
exit $RC
