#!/usr/bin/env bash

# Docker 컨테이너가 시작될 때 SSH, cron, agent-app을 같이 띄우는 스크립트다.
# Dockerfile의 CMD에서 이 파일을 실행한다.
set -u

# sshd가 사용할 런타임 디렉토리를 만든다.
mkdir -p /run/sshd

# UFW 기본 정책을 설정한다.
# Docker 환경에서는 UFW/iptables가 실패할 수 있으므로 || true로 컨테이너 시작 자체는 막지 않는다.
ufw default deny incoming >/dev/null 2>&1 || true
ufw default allow outgoing >/dev/null 2>&1 || true

# 실습에서 필요한 포트만 허용한다.
# 20022는 SSH, 15034는 agent-app 서비스 포트다.
ufw allow 20022/tcp >/dev/null 2>&1 || true
ufw allow 15034/tcp >/dev/null 2>&1 || true
ufw --force enable >/dev/null 2>&1 || true

# SSH와 cron 서비스를 시작한다.
service ssh start
service cron start

# agent-app이 아직 떠 있지 않으면 agent-admin 계정으로 실행한다.
# nohup과 &를 사용해서 백그라운드로 실행하고, 출력은 agent-app.log에 저장한다.
if ! pgrep -af agent-app >/dev/null 2>&1; then
    su - agent-admin -c '. /etc/profile.d/agent-env.sh; nohup "$AGENT_HOME/agent-app" >> "$AGENT_LOG_DIR/agent-app.log" 2>&1 &'
fi

# 컨테이너의 메인 프로세스가 끝나면 컨테이너도 종료된다.
# tail -f /dev/null은 컨테이너가 계속 살아 있게 하는 대기 명령이다.
tail -f /dev/null
