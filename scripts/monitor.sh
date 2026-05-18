#!/usr/bin/env bash

# 없는 변수를 사용하면 바로 오류로 멈춘다.
# 예: LOG_DIR 같은 변수를 오타 내면 빈 값으로 계속 진행하지 않고 실패하게 만든다.
set -u

# 감시할 서버 프로그램 이름이다.
# pgrep -f가 이 이름을 기준으로 실행 중인 프로세스를 찾는다.
APP_NAME="agent-app"

# 앱이 열어야 하는 포트다.
# AGENT_PORT 환경 변수가 있으면 그 값을 쓰고, 없으면 기본값 15034를 쓴다.
APP_PORT="${AGENT_PORT:-15034}"

# 로그를 저장할 디렉토리다.
# AGENT_LOG_DIR 환경 변수가 있으면 그 값을 쓰고, 없으면 /var/log/agent-app을 쓴다.
LOG_DIR="${AGENT_LOG_DIR:-/var/log/agent-app}"
LOG_FILE="$LOG_DIR/monitor.log"

# monitor.log가 10MB 이상 커지면 로그 파일을 rotate한다.
# 10 * 1024 * 1024 = 10MB를 byte 단위로 표현한 값이다.
MAX_LOG_SIZE=$((10 * 1024 * 1024))

# monitor.log.1부터 monitor.log.10까지 최대 10개 백업 파일을 유지한다.
MAX_LOG_FILES=10

print_line() {
    # 화면 출력 형식을 한 곳에서 관리하기 위한 작은 함수다.
    echo "$1"
}

rotate_log_if_needed() {
    # 로그 파일이 아직 없으면 회전할 대상이 없으므로 그냥 끝낸다.
    if [ ! -f "$LOG_FILE" ]; then
        return 0
    fi

    local size
    # stat -c %s는 파일 크기를 byte 단위 숫자로 출력한다.
    size=$(stat -c %s "$LOG_FILE")

    # 로그 파일이 10MB보다 작으면 회전하지 않는다.
    if [ "$size" -lt "$MAX_LOG_SIZE" ]; then
        return 0
    fi

    # 가장 오래된 백업 파일을 먼저 지운다.
    # 예: MAX_LOG_FILES=10이면 monitor.log.10을 삭제한다.
    # 그래야 아래에서 monitor.log.9를 monitor.log.10으로 안전하게 밀어낼 수 있다.
    rm -f "$LOG_FILE.$MAX_LOG_FILES"

    # 오래된 백업 파일 번호를 뒤로 민다.
    # 예: monitor.log.9 -> monitor.log.10, monitor.log.8 -> monitor.log.9
    local i
    i=$((MAX_LOG_FILES - 1))

    while [ "$i" -ge 1 ]; do
        if [ -f "$LOG_FILE.$i" ]; then
            mv "$LOG_FILE.$i" "$LOG_FILE.$((i + 1))"
        fi
        i=$((i - 1))
    done

    # 현재 monitor.log를 monitor.log.1로 백업하고 새 빈 monitor.log를 만든다.
    mv "$LOG_FILE" "$LOG_FILE.1"
    touch "$LOG_FILE"
}

find_app_pid() {
    # pgrep -f는 프로세스 이름뿐 아니라 실행 명령 전체에서 APP_NAME을 찾는다.
    # head -n 1은 여러 PID가 나올 때 첫 번째 PID만 사용하기 위한 처리다.
    pgrep -f "$APP_NAME" | head -n 1
}

check_firewall() {
    # UFW가 설치되어 있으면 UFW 상태를 먼저 확인한다.
    if command -v ufw >/dev/null 2>&1; then
        # ufw status는 권한 오류를 stderr로 출력할 수 있으므로 2>/dev/null로 숨긴다.
        # Status: active가 있으면 방화벽 활성 상태로 판단한다.
        if ufw status 2>/dev/null | grep -q "Status: active"; then
            print_line "Firewall UFW... [OK]"
        else
            print_line "Firewall UFW... [WARNING] inactive"
        fi
        return 0
    fi

    # firewalld를 쓰는 환경이면 firewall-cmd로 상태를 확인한다.
    if command -v firewall-cmd >/dev/null 2>&1; then
        if firewall-cmd --state 2>/dev/null | grep -q "running"; then
            print_line "Firewall firewalld... [OK]"
        else
            print_line "Firewall firewalld... [WARNING] inactive"
        fi
        return 0
    fi

    # UFW와 firewalld가 모두 없으면 경고만 출력한다.
    # 방화벽 확인 실패는 리소스 기록 자체를 막을 정도의 치명적 실패는 아니다.
    print_line "Firewall... [WARNING] ufw/firewalld not found"
}

get_cpu_usage() {
    # top -bn1은 CPU 상태를 한 번만 출력한다.
    # idle은 쉬고 있는 CPU 비율이다.
    # CPU 사용률은 100 - idle로 계산한다.
    top -bn1 | awk -F',' '/Cpu/ {
        idle=$4
        gsub(/[^0-9.]/, "", idle)
        printf "%.1f", 100 - idle
    }'
}

get_mem_usage() {
    # free의 Mem 줄에서 전체 메모리($2)와 사용 중인 메모리($3)를 가져온다.
    # 사용률 = 사용 중인 메모리 / 전체 메모리 * 100
    free | awk '/Mem:/ {
        printf "%.1f", ($3 / $2) * 100
    }'
}

get_disk_usage() {
    # df /는 루트 파티션의 디스크 사용량을 보여준다.
    # 두 번째 줄의 다섯 번째 칸이 Used% 값이다.
    df / | awk 'NR==2 {
        gsub(/%/, "", $5)
        print $5
    }'
}

warn_if_high() {
    local name="$1"
    local value="$2"
    local limit="$3"

    # awk BEGIN에서 숫자 비교를 한다.
    # value가 limit보다 크면 경고를 출력한다.
    if awk "BEGIN { exit !($value > $limit) }"; then
        print_line "[WARNING] $name usage is high: $value%"
    fi
}

# 로그 디렉토리가 없으면 만든다.
mkdir -p "$LOG_DIR"

# agent-app PID를 찾는다.
PID=$(find_app_pid)

print_line "====== SYSTEM MONITOR RESULT ======"
print_line ""
print_line "[HEALTH CHECK]"

# 프로세스가 없으면 앱이 죽은 상태이므로 치명적 실패로 보고 exit 1로 종료한다.
if [ -z "$PID" ]; then
    print_line "Checking process '$APP_NAME'... [FAIL]"
    exit 1
fi

print_line "Checking process '$APP_NAME'... [OK] (PID: $PID)"

# ss로 LISTEN 중인 포트 목록을 보고 APP_PORT가 열려 있는지 확인한다.
# 포트가 닫혀 있으면 외부 요청을 받을 수 없으므로 exit 1로 종료한다.
if ss -tuln | awk '{print $5}' | grep -q ":$APP_PORT$"; then
    print_line "Checking port $APP_PORT... [OK]"
else
    print_line "Checking port $APP_PORT... [FAIL]"
    exit 1
fi

check_firewall

# 시스템 전체 CPU, MEM, DISK 사용률을 수집한다.
CPU_USAGE=$(get_cpu_usage)
MEM_USAGE=$(get_mem_usage)
DISK_USED=$(get_disk_usage)

print_line ""
print_line "[RESOURCE MONITORING]"
print_line "CPU Usage : $CPU_USAGE%"
print_line "MEM Usage : $MEM_USAGE%"
print_line "DISK Used : $DISK_USED%"

# 임계값 초과는 경고만 출력한다.
# 리소스가 높아도 상태 기록은 계속 남기는 것이 운영상 더 중요하다.
warn_if_high "CPU" "$CPU_USAGE" 20
warn_if_high "MEM" "$MEM_USAGE" 10
warn_if_high "DISK" "$DISK_USED" 80

# 로그 기록 전에 크기를 확인하고 필요하면 rotate한다.
rotate_log_if_needed

# 한 줄이 하나의 측정 결과가 되도록 고정 포맷으로 기록한다.
# >>는 기존 로그를 지우지 않고 파일 끝에 추가한다.
NOW=$(date '+%Y-%m-%d %H:%M:%S')
echo "[$NOW] PID:$PID CPU:$CPU_USAGE% MEM:$MEM_USAGE% DISK_USED:$DISK_USED%" >> "$LOG_FILE"
