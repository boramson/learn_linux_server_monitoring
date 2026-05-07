# 리눅스 서버 관제 자동화 — 단계별 실행 가이드

> **환경 전제**: Ubuntu 22.04 LTS (컨테이너 또는 VM)  
> 모든 명령어는 **Ubuntu 서버 내부**에서 실행한다.  
> macOS 로컬이 아닌 **리눅스 환경**임에 주의.

---

## 목차

1. [파일 서버로 복사](#0-파일-서버로-복사)
2. [SSH 설정](#1-ssh-설정)
3. [방화벽 설정](#2-방화벽-설정-ufw)
4. [계정·그룹·권한 체계](#3-계정그룹권한-체계)
5. [애플리케이션 실행 환경 구성](#4-애플리케이션-실행-환경-구성)
6. [monitor.sh 배치 및 검증](#5-monitorsh-배치-및-검증)
7. [cron 등록](#6-cron-등록)
8. [보너스: report.sh · archive.sh](#7-보너스-reportsh--archivesh)
9. [수행 내역서 체크리스트](#8-수행-내역서-체크리스트)

---

## 0. 파일 서버로 복사

macOS 로컬에서 만든 스크립트 3개를 Ubuntu 서버로 전송한다.

```bash
# macOS 터미널에서 실행 (서버 IP·포트는 환경에 맞게 수정)
scp -P 22 monitor.sh report.sh archive.sh user@<서버IP>:~
```

> Docker 컨테이너라면 `docker cp monitor.sh <컨테이너명>:/root/` 방식을 사용한다.

---

## 1. SSH 설정

**목표**: 포트 20022로 변경, Root 원격 로그인 차단

```bash
sudo nano /etc/ssh/sshd_config
```

아래 두 줄을 찾아 수정(없으면 추가):

```
Port 20022
PermitRootLogin no
```

저장 후 재시작:

```bash
sudo systemctl restart sshd
```

**검증**

```bash
sudo ss -tulnp | grep sshd
# 출력 예: tcp  LISTEN  0  128  0.0.0.0:20022  ...
```

> ⚠️ 포트를 바꾼 뒤에는 새 SSH 세션을 `-p 20022`로 접속 확인 후 기존 세션을 닫는다.

---

## 2. 방화벽 설정 (UFW)

**목표**: TCP 20022(SSH), TCP 15034(APP)만 허용

```bash
# UFW 초기화 후 기본 정책 설정
sudo ufw --force reset
sudo ufw default deny incoming
sudo ufw default allow outgoing

# 필요 포트만 허용
sudo ufw allow 20022/tcp
sudo ufw allow 15034/tcp

# UFW 활성화
sudo ufw --force enable
```

**검증**

```bash
sudo ufw status
# 출력 예:
# Status: active
# To                         Action      From
# 20022/tcp                  ALLOW       Anywhere
# 15034/tcp                  ALLOW       Anywhere
```

---

## 3. 계정·그룹·권한 체계

### 3-1. 그룹 생성

```bash
sudo groupadd agent-common
sudo groupadd agent-core
```

### 3-2. 계정 생성

```bash
sudo useradd -m -s /bin/bash agent-admin
sudo useradd -m -s /bin/bash agent-dev
sudo useradd -m -s /bin/bash agent-test

# 비밀번호 설정 (각 계정마다)
sudo passwd agent-admin
sudo passwd agent-dev
sudo passwd agent-test
```

### 3-3. 그룹 멤버 추가

```bash
# agent-common: admin, dev, test
sudo usermod -aG agent-common agent-admin
sudo usermod -aG agent-common agent-dev
sudo usermod -aG agent-common agent-test

# agent-core: admin, dev
sudo usermod -aG agent-core agent-admin
sudo usermod -aG agent-core agent-dev
```

**검증**

```bash
id agent-admin   # agent-common, agent-core 포함 확인
id agent-dev     # agent-common, agent-core 포함 확인
id agent-test    # agent-common만 포함 확인
```

### 3-4. AGENT_HOME 디렉토리 구조 생성

```bash
AGENT_HOME=/home/agent-admin/agent-app

sudo mkdir -p ${AGENT_HOME}/upload_files
sudo mkdir -p ${AGENT_HOME}/api_keys
sudo mkdir -p ${AGENT_HOME}/bin
sudo mkdir -p /var/log/agent-app
```

### 3-5. 소유자·권한 설정

```bash
# AGENT_HOME 전체 소유자
sudo chown -R agent-admin:agent-core ${AGENT_HOME}

# upload_files: agent-common 그룹, R/W
sudo chown agent-admin:agent-common ${AGENT_HOME}/upload_files
sudo chmod 2770 ${AGENT_HOME}/upload_files   # setgid 포함

# api_keys: agent-core ONLY, R/W
sudo chown agent-admin:agent-core ${AGENT_HOME}/api_keys
sudo chmod 2770 ${AGENT_HOME}/api_keys

# /var/log/agent-app: agent-core ONLY, R/W
sudo chown agent-admin:agent-core /var/log/agent-app
sudo chmod 2770 /var/log/agent-app
```

**ACL 추가 (선택 — getfacl/setfacl 사용 시)**

```bash
sudo apt-get install -y acl   # acl 미설치 시

# upload_files: agent-common 멤버 RWX
sudo setfacl -m g:agent-common:rwx ${AGENT_HOME}/upload_files
sudo setfacl -d -m g:agent-common:rwx ${AGENT_HOME}/upload_files

# api_keys: agent-core 멤버 RWX
sudo setfacl -m g:agent-core:rwx ${AGENT_HOME}/api_keys
sudo setfacl -d -m g:agent-core:rwx ${AGENT_HOME}/api_keys

# /var/log/agent-app: agent-core 멤버 RWX
sudo setfacl -m g:agent-core:rwx /var/log/agent-app
sudo setfacl -d -m g:agent-core:rwx /var/log/agent-app
```

**검증**

```bash
ls -l /home/agent-admin/
ls -l ${AGENT_HOME}/
getfacl ${AGENT_HOME}/upload_files
getfacl ${AGENT_HOME}/api_keys
```

---

## 4. 애플리케이션 실행 환경 구성

### 4-1. 환경 변수 설정

`agent-admin` 계정의 `~/.bashrc` 또는 `/etc/environment`에 추가:

```bash
sudo -u agent-admin bash -c 'cat >> ~/.bashrc << "EOF"

# Agent App Environment
export AGENT_HOME=/home/agent-admin/agent-app
export AGENT_PORT=15034
export AGENT_UPLOAD_DIR=\$AGENT_HOME/upload_files
export AGENT_KEY_PATH=\$AGENT_HOME/api_keys/t_secret.key
export AGENT_LOG_DIR=/var/log/agent-app
EOF'
```

### 4-2. 키 파일 생성

```bash
sudo -u agent-admin bash -c 'echo "agent_api_key_test" > /home/agent-admin/agent-app/api_keys/t_secret.key'
sudo chmod 640 /home/agent-admin/agent-app/api_keys/t_secret.key
sudo chown agent-admin:agent-core /home/agent-admin/agent-app/api_keys/t_secret.key
```

**검증**

```bash
cat /home/agent-admin/agent-app/api_keys/t_secret.key
# 출력: agent_api_key_test
```

### 4-3. Python 앱 배치

제공받은 앱 파일(`agent_app.py`)을 `$AGENT_HOME`에 배치:

```bash
sudo mv agent_app.py /home/agent-admin/agent-app/
sudo chown agent-admin:agent-core /home/agent-admin/agent-app/agent_app.py
```

### 4-4. 앱 실행 (일반 계정으로)

```bash
sudo -u agent-admin bash -l -c '
  export AGENT_HOME=/home/agent-admin/agent-app
  export AGENT_PORT=15034
  export AGENT_UPLOAD_DIR=$AGENT_HOME/upload_files
  export AGENT_KEY_PATH=$AGENT_HOME/api_keys/t_secret.key
  export AGENT_LOG_DIR=/var/log/agent-app
  python3 $AGENT_HOME/agent_app.py
'
```

**성공 기준**: Boot Sequence 5단계 모두 `[OK]`, 마지막 줄에 `Agent READY` 출력

**포트 LISTEN 검증** (다른 터미널에서):

```bash
ss -tulnp | grep 15034
# tcp  LISTEN  0  ...  0.0.0.0:15034  ...
```

---

## 5. monitor.sh 배치 및 검증

### 5-1. 스크립트 배치

```bash
sudo cp monitor.sh /home/agent-admin/agent-app/bin/monitor.sh
sudo chown agent-dev:agent-core /home/agent-admin/agent-app/bin/monitor.sh
sudo chmod 750 /home/agent-admin/agent-app/bin/monitor.sh
```

**검증**

```bash
ls -l /home/agent-admin/agent-app/bin/monitor.sh
# -rwxr-x---  1  agent-dev  agent-core  ...  monitor.sh
```

### 5-2. 수동 실행 테스트

앱이 실행 중인 상태에서:

```bash
sudo -u agent-admin bash -l -c '
  export AGENT_HOME=/home/agent-admin/agent-app
  export AGENT_PORT=15034
  export AGENT_LOG_DIR=/var/log/agent-app
  /home/agent-admin/agent-app/bin/monitor.sh
'
```

**예상 출력**:

```
====== SYSTEM MONITOR RESULT ======

[HEALTH CHECK]
Checking process 'agent_app.py'... [OK] (PID: XXXXX)
Checking port 15034... [OK]

[FIREWALL CHECK]
Checking firewall status... [OK] Firewall is active

[RESOURCE MONITORING]
CPU Usage   : 2.5%
MEM Usage   : 45.3%
DISK Used   : 23%

[INFO] Log appended: /var/log/agent-app/monitor.log

======================================
```

**로그 파일 확인**:

```bash
tail -5 /var/log/agent-app/monitor.log
```

---

## 6. cron 등록

`agent-admin` 계정의 crontab에 매분 실행 등록:

```bash
sudo -u agent-admin bash -c 'crontab -l 2>/dev/null; echo "* * * * * AGENT_HOME=/home/agent-admin/agent-app AGENT_PORT=15034 AGENT_LOG_DIR=/var/log/agent-app /home/agent-admin/agent-app/bin/monitor.sh >> /var/log/agent-app/monitor-cron.log 2>&1"' | sudo -u agent-admin crontab -
```

**등록 확인**:

```bash
sudo -u agent-admin crontab -l
```

**자동 실행 검증** (1~2분 후):

```bash
# 로그 라인 수가 늘어나는지 확인
wc -l /var/log/agent-app/monitor.log

# 1분 대기 후 다시 확인
sleep 65
wc -l /var/log/agent-app/monitor.log

# 또는 실시간으로 모니터링
tail -f /var/log/agent-app/monitor.log
```

---

## 7. 보너스: report.sh · archive.sh

### report.sh 배치 및 실행

```bash
sudo cp report.sh /home/agent-admin/agent-app/bin/report.sh
sudo chown agent-dev:agent-core /home/agent-admin/agent-app/bin/report.sh
sudo chmod 750 /home/agent-admin/agent-app/bin/report.sh

# 전체 로그 분석
sudo -u agent-admin bash -l -c '
  export AGENT_LOG_DIR=/var/log/agent-app
  /home/agent-admin/agent-app/bin/report.sh
'

# 시간 구간 필터 분석
sudo -u agent-admin bash -l -c '
  export AGENT_LOG_DIR=/var/log/agent-app
  /home/agent-admin/agent-app/bin/report.sh "2026-02-25 13:00:00" "2026-02-25 15:00:00"
'
```

### archive.sh 배치 및 실행

```bash
sudo cp archive.sh /home/agent-admin/agent-app/bin/archive.sh
sudo chown agent-dev:agent-core /home/agent-admin/agent-app/bin/archive.sh
sudo chmod 750 /home/agent-admin/agent-app/bin/archive.sh

# 아카이브 디렉토리 사전 생성
sudo mkdir -p /var/log/monitor/agent-app/archive
sudo chown -R agent-admin:agent-core /var/log/monitor
sudo chmod -R 770 /var/log/monitor

# 실행
sudo -u agent-admin bash -l -c '
  export AGENT_LOG_DIR=/var/log/agent-app
  /home/agent-admin/agent-app/bin/archive.sh
'
```

---

## 8. 수행 내역서 체크리스트

제출 문서에 아래 항목별로 **명령어 + 출력 스크린샷**을 포함한다.

| # | 항목 | 검증 명령어 |
|---|------|------------|
| 1 | SSH 포트(20022) 변경 확인 | `sudo ss -tulnp \| grep sshd` |
| 2 | Root 원격 접속 차단 확인 | `sudo grep -E "^Port\|^PermitRootLogin" /etc/ssh/sshd_config` |
| 3 | 방화벽 활성화 및 포트 허용 확인 | `sudo ufw status` |
| 4 | 계정/그룹 생성 확인 | `id agent-admin && id agent-dev && id agent-test` |
| 5 | 디렉토리 구조 및 권한 확인 | `ls -l /home/agent-admin/agent-app/ && getfacl /home/agent-admin/agent-app/upload_files` |
| 6 | 앱 Boot Sequence [OK] 확인 | 앱 실행 후 터미널 출력 캡처 |
| 7 | monitor.sh 실행 결과 확인 | 스크립트 실행 후 터미널 출력 캡처 |
| 8 | monitor.log 누적 기록 확인 | `tail -10 /var/log/agent-app/monitor.log` |
| 9 | crontab 등록 확인 | `sudo -u agent-admin crontab -l` |
| 10 | cron 자동 실행 확인 (1분 후 라인 증가) | `wc -l /var/log/agent-app/monitor.log` 비교 |

---

## 참고: 디렉토리 최종 구조

```
/home/agent-admin/agent-app/         (AGENT_HOME)
├── agent_app.py                      ← 제공된 Python 앱
├── bin/
│   ├── monitor.sh                    ← 소유자:agent-dev / 그룹:agent-core / 권한:750
│   ├── report.sh                     ← (보너스)
│   └── archive.sh                    ← (보너스)
├── upload_files/                     ← 그룹:agent-common / 권한:2770
└── api_keys/
    └── t_secret.key                  ← 내용: agent_api_key_test

/var/log/agent-app/
└── monitor.log                       ← 그룹:agent-core / 권한:2770

/var/log/monitor/agent-app/archive/  ← (보너스) .gz 파일 보관
```
