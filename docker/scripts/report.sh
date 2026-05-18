#!/usr/bin/env bash

# 없는 변수를 사용하면 바로 오류로 멈춘다.
set -u

# 분석할 monitor.log 위치다.
# AGENT_LOG_DIR이 있으면 그 값을 쓰고, 없으면 /var/log/agent-app을 기본값으로 쓴다.
LOG_FILE="${AGENT_LOG_DIR:-/var/log/agent-app}/monitor.log"

# 첫 번째 인자는 분석 시작 시간이다.
# 값이 없으면 전체 로그를 분석한다.
START_TIME="${1:-}"

# 두 번째 인자는 분석 종료 시간이다.
END_TIME="${2:-}"

# 로그 파일이 없으면 분석할 대상이 없으므로 경고만 출력하고 정상 종료한다.
if [ ! -f "$LOG_FILE" ]; then
    echo "[WARNING] log file not found: $LOG_FILE"
    exit 0
fi

# 시작 시간만 있고 종료 시간이 없으면 구간을 정할 수 없으므로 사용법을 알려준다.
if [ -n "$START_TIME" ] && [ -z "$END_TIME" ]; then
    echo "[ERROR] END_TIME is required when START_TIME is provided"
    echo "Usage: $0 \"YYYY-MM-DD HH:MM:SS\" \"YYYY-MM-DD HH:MM:SS\""
    exit 1
fi

# 종료 시간만 있고 시작 시간이 없어도 구간을 정할 수 없다.
if [ -z "$START_TIME" ] && [ -n "$END_TIME" ]; then
    echo "[ERROR] START_TIME is required when END_TIME is provided"
    echo "Usage: $0 \"YYYY-MM-DD HH:MM:SS\" \"YYYY-MM-DD HH:MM:SS\""
    exit 1
fi

# awk로 monitor.log를 한 줄씩 읽으며 CPU/MEM/DISK 값을 계산한다.
awk -v start="$START_TIME" -v end="$END_TIME" '
    function clean_percent(value) {
        # CPU:2.1% 같은 값에서 숫자와 점만 남긴다.
        gsub(/[^0-9.]/, "", value)
        return value + 0
    }

    function update_stats(name, value) {
        # name은 CPU, MEM, DISK 중 하나다.
        # count는 샘플 수, sum은 합계다.
        count[name]++
        sum[name] += value

        # 첫 값이거나 기존 최대값보다 크면 max를 갱신한다.
        if (count[name] == 1 || value > max[name]) {
            max[name] = value
        }

        # 첫 값이거나 기존 최소값보다 작으면 min을 갱신한다.
        if (count[name] == 1 || value < min[name]) {
            min[name] = value
        }
    }

    {
        # 로그 줄 앞부분 [YYYY-MM-DD HH:MM:SS]에서 시간만 잘라낸다.
        log_time = substr($0, 2, 19)

        # 시작 시간이 지정되어 있고 로그 시간이 시작 시간보다 이전이면 건너뛴다.
        if (start != "" && log_time < start) {
            next
        }

        # 종료 시간이 지정되어 있고 로그 시간이 종료 시간보다 이후이면 건너뛴다.
        if (end != "" && log_time > end) {
            next
        }

        cpu = ""
        mem = ""
        disk = ""

        # 한 줄의 각 칸을 보면서 CPU:, MEM:, DISK_USED: 값을 찾는다.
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

        # 필요한 값 중 하나라도 없으면 잘못된 로그 줄로 보고 건너뛴다.
        if (cpu == "" || mem == "" || disk == "") {
            next
        }

        update_stats("CPU", cpu)
        update_stats("MEM", mem)
        update_stats("DISK", disk)
    }

    END {
        # 조건에 맞는 로그가 하나도 없으면 경고만 출력하고 끝낸다.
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

        # 평균은 합계 / 샘플 수로 계산한다.
        printf "Samples : %d\n", count["CPU"]
        printf "CPU  avg: %.1f%% max: %.1f%% min: %.1f%%\n", sum["CPU"] / count["CPU"], max["CPU"], min["CPU"]
        printf "MEM  avg: %.1f%% max: %.1f%% min: %.1f%%\n", sum["MEM"] / count["MEM"], max["MEM"], min["MEM"]
        printf "DISK avg: %.1f%% max: %.1f%% min: %.1f%%\n", sum["DISK"] / count["DISK"], max["DISK"], min["DISK"]
    }
' "$LOG_FILE"
