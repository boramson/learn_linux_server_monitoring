#!/usr/bin/env bash

# 없는 변수를 사용하면 바로 오류로 멈춘다.
set -u

# 원본 로그가 있는 디렉토리다.
# AGENT_LOG_DIR이 있으면 그 값을 쓰고, 없으면 /var/log/agent-app을 기본값으로 쓴다.
LOG_DIR="${AGENT_LOG_DIR:-/var/log/agent-app}"

# 오래된 로그를 압축해서 보관할 아카이브 디렉토리다.
ARCHIVE_DIR="/var/log/monitor/agent-app/archive"

# 압축 파일 이름이 겹치지 않도록 현재 시간을 붙인다.
TODAY=$(date '+%Y%m%d%H%M%S')

# 원본 로그 디렉토리가 없으면 압축할 대상도 없으므로 경고만 출력하고 정상 종료한다.
if [ ! -d "$LOG_DIR" ]; then
    echo "[WARNING] log directory not found: $LOG_DIR"
    exit 0
fi

# 아카이브 디렉토리가 없으면 만든다.
# 실패하면 권한 문제일 가능성이 높으므로 오류로 종료한다.
if ! mkdir -p "$ARCHIVE_DIR" 2>/dev/null; then
    echo "[ERROR] cannot create archive directory: $ARCHIVE_DIR"
    exit 1
fi

# 아카이브 디렉토리에 쓸 수 없으면 압축 파일을 저장할 수 없으므로 오류로 종료한다.
if [ ! -w "$ARCHIVE_DIR" ]; then
    echo "[ERROR] archive directory is not writable: $ARCHIVE_DIR"
    exit 1
fi

# 7일 이상 지난 .log 파일 목록을 배열에 담는다.
# find의 -mtime +6은 6일보다 오래된 파일, 즉 보통 7일 이상 지난 파일을 뜻한다.
mapfile -t OLD_LOG_FILES < <(find "$LOG_DIR" -maxdepth 1 -type f -name "*.log" -mtime +6)

# 오래된 로그가 없어도 실패가 아니다.
if [ "${#OLD_LOG_FILES[@]}" -eq 0 ]; then
    echo "[INFO] no log files older than 7 days"
fi

for log_file in "${OLD_LOG_FILES[@]}"; do
    # 전체 경로에서 파일 이름만 뽑는다.
    base_name=$(basename "$log_file")

    # 예: monitor.log.20260518153000.gz
    archive_file="$ARCHIVE_DIR/${base_name}.${TODAY}.gz"

    # gzip -c는 원본 파일을 직접 바꾸지 않고 압축 결과를 stdout으로 출력한다.
    # 그 출력을 archive_file에 저장한다.
    if gzip -c "$log_file" > "$archive_file"; then
        # 압축이 성공했을 때만 원본 오래된 로그를 삭제한다.
        rm -f "$log_file"
        echo "[OK] archived: $log_file -> $archive_file"
    else
        # 압축 실패 시 깨진 archive_file이 남지 않도록 삭제한다.
        echo "[WARNING] failed to archive: $log_file"
        rm -f "$archive_file"
    fi
done

# 30일 이상 지난 .gz 아카이브 파일 목록을 배열에 담는다.
# -mtime +29는 29일보다 오래된 파일, 즉 보통 30일 이상 지난 파일을 뜻한다.
mapfile -t OLD_ARCHIVE_FILES < <(find "$ARCHIVE_DIR" -maxdepth 1 -type f -name "*.gz" -mtime +29)

if [ "${#OLD_ARCHIVE_FILES[@]}" -eq 0 ]; then
    echo "[INFO] no archive files older than 30 days"
else
    for archive_file in "${OLD_ARCHIVE_FILES[@]}"; do
        # 30일 이상 지난 아카이브는 보존 정책에 따라 삭제한다.
        rm -f "$archive_file"
        echo "[OK] deleted old archive: $archive_file"
    done
fi
