#!/bin/bash
# report.sh - monitor.log 분석 및 요약 리포트 출력 (보너스 1)
# 사용법: ./report.sh [시작시각 종료시각]
#   예시: ./report.sh "2026-02-25 13:00:00" "2026-02-25 15:00:00"

AGENT_LOG_DIR="${AGENT_LOG_DIR:-/var/log/agent-app}"
LOG_FILE="${AGENT_LOG_DIR}/monitor.log"

# ──────────────────────────────────────────
# 로그 파일 존재 확인
# ──────────────────────────────────────────
if [ ! -f "$LOG_FILE" ]; then
    echo "[ERROR] Log file not found: ${LOG_FILE}"
    exit 1
fi

# ──────────────────────────────────────────
# 시간 필터링 (선택 인수)
# ──────────────────────────────────────────
START_TIME="$1"
END_TIME="$2"

if [ -n "$START_TIME" ] && [ -n "$END_TIME" ]; then
    echo "[INFO] Filtering: ${START_TIME} ~ ${END_TIME}"
    # 해당 구간의 로그만 추출
    DATA=$(awk -v s="$START_TIME" -v e="$END_TIME" '{
        ts = substr($0, 2, 19)
        if (ts >= s && ts <= e) print $0
    }' "$LOG_FILE")
else
    DATA=$(cat "$LOG_FILE")
fi

if [ -z "$DATA" ]; then
    echo "[ERROR] No log data found in the specified range."
    exit 1
fi

# ──────────────────────────────────────────
# 통계 계산 (awk 사용)
# ──────────────────────────────────────────
STATS=$(echo "$DATA" | awk '
{
    # CPU
    match($0, /CPU:([0-9.]+)%/, cpu_arr)
    cpu = cpu_arr[1] + 0

    # MEM
    match($0, /MEM:([0-9.]+)%/, mem_arr)
    mem = mem_arr[1] + 0

    # DISK_USED
    match($0, /DISK_USED:([0-9]+)%/, disk_arr)
    disk = disk_arr[1] + 0

    # 타임스탬프
    ts = substr($0, 2, 19)

    n++

    # CPU
    cpu_sum += cpu
    if (n == 1 || cpu > cpu_max) { cpu_max = cpu; cpu_max_ts = ts }
    if (n == 1 || cpu < cpu_min) { cpu_min = cpu; cpu_min_ts = ts }

    # MEM
    mem_sum += mem
    if (n == 1 || mem > mem_max) { mem_max = mem; mem_max_ts = ts }
    if (n == 1 || mem < mem_min) { mem_min = mem; mem_min_ts = ts }

    # DISK
    disk_sum += disk
    if (n == 1 || disk > disk_max) { disk_max = disk; disk_max_ts = ts }
    if (n == 1 || disk < disk_min) { disk_min = disk; disk_min_ts = ts }
}
END {
    if (n == 0) { print "NO_DATA"; exit }
    printf "CPU_AVG=%.1f\n", cpu_sum / n
    printf "CPU_MAX=%.1f\n", cpu_max
    printf "CPU_MAX_TS=%s\n", cpu_max_ts
    printf "CPU_MIN=%.1f\n", cpu_min
    printf "CPU_MIN_TS=%s\n", cpu_min_ts
    printf "MEM_AVG=%.1f\n", mem_sum / n
    printf "MEM_MAX=%.1f\n", mem_max
    printf "MEM_MAX_TS=%s\n", mem_max_ts
    printf "MEM_MIN=%.1f\n", mem_min
    printf "MEM_MIN_TS=%s\n", mem_min_ts
    printf "DISK_AVG=%.0f\n", disk_sum / n
    printf "DISK_MAX=%d\n", disk_max
    printf "DISK_MAX_TS=%s\n", disk_max_ts
    printf "DISK_MIN=%d\n", disk_min
    printf "DISK_MIN_TS=%s\n", disk_min_ts
    printf "SAMPLES=%d\n", n
}
')

if echo "$STATS" | grep -q "NO_DATA"; then
    echo "[ERROR] No parseable log data."
    exit 1
fi

# 변수로 로드
eval "$STATS"

# ──────────────────────────────────────────
# 결과 출력
# ──────────────────────────────────────────
echo "====== STATISTICS REPORT ======"
echo "  [CPU]"
echo "    Average : ${CPU_AVG}%"
echo "    Maximum : ${CPU_MAX}% at ${CPU_MAX_TS}"
echo "    Minimum : ${CPU_MIN}% at ${CPU_MIN_TS}"
echo "  [Memory]"
echo "    Average : ${MEM_AVG}%"
echo "    Maximum : ${MEM_MAX}% at ${MEM_MAX_TS}"
echo "    Minimum : ${MEM_MIN}% at ${MEM_MIN_TS}"
echo "  [Disk]"
echo "    Average : ${DISK_AVG}%"
echo "    Maximum : ${DISK_MAX}% at ${DISK_MAX_TS}"
echo "    Minimum : ${DISK_MIN}% at ${DISK_MIN_TS}"
echo "  [Samples]"
echo "    Data Points: ${SAMPLES} samples"
echo "================================"
