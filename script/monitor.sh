#!/bin/bash
# monitor.sh - 시스템 상태 수집 및 로깅 스크립트
# 위치: $AGENT_HOME/bin/monitor.sh
# 소유자: agent-dev / 그룹: agent-core / 권한: 750

# ──────────────────────────────────────────
# 환경 변수 기본값 설정
# ──────────────────────────────────────────
AGENT_HOME="${AGENT_HOME:-/home/agent-admin/agent-app}"
AGENT_PORT="${AGENT_PORT:-15034}"
AGENT_LOG_DIR="${AGENT_LOG_DIR:-/var/log/agent-app}"
LOG_FILE="${AGENT_LOG_DIR}/monitor.log"
APP_PROCESS="agent_app.py"

# 로그 로테이션 설정
LOG_MAX_SIZE=$((10 * 1024 * 1024))  # 10MB
LOG_MAX_FILES=10

# ──────────────────────────────────────────
# 함수: 로그 로테이션 (스크립트 자체 구현)
# ──────────────────────────────────────────
rotate_log() {
    if [ ! -f "$LOG_FILE" ]; then
        return
    fi

    local current_size
    current_size=$(stat -c%s "$LOG_FILE" 2>/dev/null || echo 0)

    if [ "$current_size" -lt "$LOG_MAX_SIZE" ]; then
        return
    fi

    # 가장 오래된 파일부터 삭제 (10개 초과 시)
    local i=$((LOG_MAX_FILES - 1))
    while [ $i -ge 1 ]; do
        local older="${LOG_FILE}.${i}"
        local newer="${LOG_FILE}.$((i - 1))"
        if [ -f "$newer" ]; then
            mv "$newer" "$older" 2>/dev/null
        fi
        i=$((i - 1))
    done

    mv "$LOG_FILE" "${LOG_FILE}.1" 2>/dev/null
    touch "$LOG_FILE"
}

# ──────────────────────────────────────────
# 출력 헤더
# ──────────────────────────────────────────
echo "====== SYSTEM MONITOR RESULT ======"
echo ""

# ──────────────────────────────────────────
# [HEALTH CHECK] 프로세스 확인
# ──────────────────────────────────────────
echo "[HEALTH CHECK]"

APP_PID=$(pgrep -f "$APP_PROCESS" 2>/dev/null | head -1)

echo -n "Checking process '${APP_PROCESS}'... "
if [ -z "$APP_PID" ]; then
    echo "[FAIL] Process not running"
    echo "[ERROR] ${APP_PROCESS} is not running. Exiting."
    exit 1
fi
echo "[OK] (PID: ${APP_PID})"

# [HEALTH CHECK] 포트 확인
echo -n "Checking port ${AGENT_PORT}... "
if ! ss -tulnp 2>/dev/null | grep -q ":${AGENT_PORT}"; then
    echo "[FAIL] Port ${AGENT_PORT} is not listening"
    echo "[ERROR] Port ${AGENT_PORT} not listening. Exiting."
    exit 1
fi
echo "[OK]"

echo ""

# ──────────────────────────────────────────
# [FIREWALL CHECK] 경고만 출력 (종료 안 함)
# ──────────────────────────────────────────
echo "[FIREWALL CHECK]"
echo -n "Checking firewall status... "

FW_STATUS="unknown"
if command -v ufw >/dev/null 2>&1; then
    if ufw status 2>/dev/null | grep -q "Status: active"; then
        FW_STATUS="active"
    else
        FW_STATUS="inactive"
    fi
elif command -v firewall-cmd >/dev/null 2>&1; then
    if firewall-cmd --state 2>/dev/null | grep -q "running"; then
        FW_STATUS="active"
    else
        FW_STATUS="inactive"
    fi
fi

if [ "$FW_STATUS" = "active" ]; then
    echo "[OK] Firewall is active"
elif [ "$FW_STATUS" = "inactive" ]; then
    echo "[WARNING] Firewall is NOT active"
else
    echo "[WARNING] Firewall status unknown (ufw/firewalld not found)"
fi

echo ""

# ──────────────────────────────────────────
# [RESOURCE MONITORING] 자원 수집
# ──────────────────────────────────────────
echo "[RESOURCE MONITORING]"

# CPU 사용률 (top 1회 실행, idle에서 계산)
CPU_IDLE=$(top -bn1 | grep "Cpu(s)" | awk '{print $8}' | sed 's/%//;s/,//')
if [ -z "$CPU_IDLE" ]; then
    # 대안: /proc/stat 기반
    CPU_IDLE=$(vmstat 1 2 | tail -1 | awk '{print $15}')
fi
CPU_USAGE=$(echo "100 - ${CPU_IDLE:-0}" | bc 2>/dev/null || echo "0")
CPU_USAGE=$(printf "%.1f" "$CPU_USAGE" 2>/dev/null || echo "$CPU_USAGE")

# 메모리 사용률
MEM_INFO=$(free | grep "^Mem:")
MEM_TOTAL=$(echo "$MEM_INFO" | awk '{print $2}')
MEM_USED=$(echo "$MEM_INFO" | awk '{print $3}')
if [ "$MEM_TOTAL" -gt 0 ] 2>/dev/null; then
    MEM_USAGE=$(echo "scale=1; $MEM_USED * 100 / $MEM_TOTAL" | bc 2>/dev/null || echo "0")
else
    MEM_USAGE="0"
fi

# 디스크 사용률 (루트 파티션)
DISK_USED=$(df / | tail -1 | awk '{print $5}' | sed 's/%//')

echo "CPU Usage   : ${CPU_USAGE}%"
echo "MEM Usage   : ${MEM_USAGE}%"
echo "DISK Used   : ${DISK_USED}%"

echo ""

# ──────────────────────────────────────────
# [WARNING] 임계값 경고 (종료 안 함)
# ──────────────────────────────────────────
CPU_INT=$(echo "$CPU_USAGE" | cut -d. -f1)
MEM_INT=$(echo "$MEM_USAGE" | cut -d. -f1)

if [ "${CPU_INT:-0}" -gt 20 ] 2>/dev/null; then
    echo "[WARNING] CPU threshold exceeded (${CPU_USAGE}% > 20%)"
fi

if [ "${MEM_INT:-0}" -gt 10 ] 2>/dev/null; then
    echo "[WARNING] MEM threshold exceeded (${MEM_USAGE}% > 10%)"
fi

if [ "${DISK_USED:-0}" -gt 80 ] 2>/dev/null; then
    echo "[WARNING] DISK threshold exceeded (${DISK_USED}% > 80%)"
fi

echo ""

# ──────────────────────────────────────────
# [LOG] 로그 파일에 기록
# ──────────────────────────────────────────

# 로그 디렉토리 존재 확인
if [ ! -d "$AGENT_LOG_DIR" ]; then
    echo "[ERROR] Log directory not found: ${AGENT_LOG_DIR}"
    exit 1
fi

# 로테이션 실행
rotate_log

# 로그 기록
TIMESTAMP=$(date "+%Y-%m-%d %H:%M:%S")
LOG_LINE="[${TIMESTAMP}] PID:${APP_PID} CPU:${CPU_USAGE}% MEM:${MEM_USAGE}% DISK_USED:${DISK_USED}%"
echo "$LOG_LINE" >> "$LOG_FILE"

echo "[INFO] Log appended: ${LOG_FILE}"
echo ""
echo "======================================"
