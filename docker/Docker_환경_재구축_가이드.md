# 🟩 Docker 환경 재구축 가이드  

## 🟢 1. 이 폴더의 목적  

이 `docker` 폴더는 이번 리눅스 서버 모니터링 실습 환경을 다시 만들기 위한 파일을 담고 있다.  

컨테이너를 직접 손으로 다시 만드는 것이 아니라, Dockerfile과 Docker Compose를 사용해서 최대한 같은 환경을 자동으로 재구축한다.  

<br><br>

## 🟢 2. Dockerfile과 Docker Compose 차이  

| 파일 | 역할 | 쉬운 설명 |  
| --- | --- | --- |
| `Dockerfile` | Docker image를 만든다 | Ubuntu 안에 패키지, 계정, 권한, 앱, 스크립트를 넣는 설계도 |  
| `docker-compose.yml` | Docker container를 실행한다 | 만든 이미지를 어떤 이름, 포트, 권한, 플랫폼으로 실행할지 정하는 실행 계획서 |  

<br>

### 🟡 Dockerfile이 하는 일  

`Dockerfile`은 컨테이너 내부 환경을 만든다.  

이번 실습 기준으로는 아래 작업을 자동으로 수행한다.  

| 작업 | 내용 |  
| --- | --- |
| 기본 OS | `ubuntu:24.04` 사용 |  
| 플랫폼 | compose에서 `linux/amd64`로 실행 |  
| 패키지 설치 | `openssh-server`, `ufw`, `cron`, `acl`, `iproute2`, `procps`, `vim` 등 설치 |  
| 계정 생성 | `agent-admin`, `agent-dev`, `agent-test` 생성 |  
| 그룹 생성 | `agent-common`, `agent-core` 생성 |  
| 디렉토리 생성 | `$AGENT_HOME`, `upload_files`, `api_keys`, `/var/log/agent-app` 생성 |  
| 권한 설정 | 소유자, 그룹, chmod, ACL 설정 |  
| 앱 복사 | repo 루트의 `agent-app`을 컨테이너 안으로 복사 |  
| 스크립트 복사 | `monitor.sh`, `report.sh`, `archive_logs.sh` 복사 |  
| SSH 설정 | SSH 포트 `20022`, root 원격 접속 차단 |  
| cron 등록 | `agent-admin` 계정 crontab에 `monitor.sh` 매분 실행 등록 |  

<br>

### 🟡 docker-compose.yml이 하는 일  

`docker-compose.yml`은 컨테이너 실행 옵션을 정한다.  

이번 실습 기준으로는 아래 내용을 담당한다.  

| 작업 | 내용 |  
| --- | --- |
| 이미지 빌드 | `docker/Dockerfile`로 이미지 생성 |  
| 컨테이너 이름 | `agent-linux` |  
| 플랫폼 | `linux/amd64` |  
| 포트 연결 | Mac `20022` -> 컨테이너 `20022`, Mac `15034` -> 컨테이너 `15034` |  
| 권한 추가 | UFW 사용을 위해 `NET_ADMIN`, `NET_RAW` 추가 |  
| 실행 유지 | 컨테이너가 꺼지지 않도록 서비스 시작 스크립트 실행 |  

<br><br>

## 🟢 3. 폴더 구조  

```text
docker/  
├── Dockerfile  
├── docker-compose.yml  
├── Docker_환경_재구축_가이드.md  
└── scripts/  
    ├── start-services.sh  
    ├── monitor.sh  
    ├── report.sh  
    └── archive_logs.sh  
```

| 파일 | 역할 |  
| --- | --- |
| `Dockerfile` | 실습용 Docker image를 만드는 파일 |  
| `docker-compose.yml` | 컨테이너 실행 설정 파일 |  
| `scripts/start-services.sh` | 컨테이너 시작 시 SSH, cron, agent-app을 실행하는 파일 |  
| `scripts/monitor.sh` | 시스템 상태를 확인하고 `monitor.log`에 기록하는 파일 |  
| `scripts/report.sh` | `monitor.log`를 분석해서 요약 리포트를 출력하는 파일 |  
| `scripts/archive_logs.sh` | 오래된 로그 압축, 이동, 삭제를 수행하는 파일 |  

<br><br>

## 🟢 4. 실행 방법

### 🟡 먼저 알아야 할 실행 원칙

이 프로젝트에서는 `Dockerfile`을 따로 실행하지 않는다.

아래 compose 명령어 하나만 실행하면 된다.

```bash
docker compose -f docker/docker-compose.yml up -d --build
```

이 명령어가 내부적으로 하는 일은 2가지다.

| 순서 | 하는 일 | 사용하는 파일 |
| --- | --- | --- |
| 1 | Docker image를 만든다 | `docker/Dockerfile` |
| 2 | Docker container를 실행한다 | `docker/docker-compose.yml` |

즉 `Dockerfile`은 사람이 직접 실행하는 파일이 아니다.

`docker-compose.yml`이 `Dockerfile`을 읽어서 알아서 빌드한다.

<br>

### 🟡 터미널 위치를 프로젝트 루트로 바꾸기

아래 명령어는 파일을 옮기는 명령어가 아니다.

터미널의 현재 작업 위치를 프로젝트 루트로 바꾸는 명령어다.

프로젝트 루트는 `agent-app`, `docker`, `docs`, `.practice` 폴더가 있는 최상위 폴더를 뜻한다.

```bash
cd /Users/ooo/ppp/prj/learn_linux_server_monitoring
```

| 명령어 | 쉬운 뜻 | 왜 하는가 |
| --- | --- | --- |
| `cd /Users/ooo/ppp/prj/learn_linux_server_monitoring` | 터미널 위치를 프로젝트 루트로 바꾼다 | compose의 build context가 repo 루트를 기준으로 잡혀 있기 때문이다 |

<br>

### 🟡 이미지 빌드와 컨테이너 실행

프로젝트 루트에서 아래 명령어를 실행한다.

```bash
docker compose -f docker/docker-compose.yml up -d --build
```

| 명령어 조각 | 쉬운 뜻 |  
| --- | --- |
| `docker compose` | Docker Compose를 실행한다 |  
| `-f docker/docker-compose.yml` | 사용할 compose 파일 위치를 지정한다 |  
| `up` | compose에 적힌 서비스를 실행한다 |  
| `-d` | 백그라운드로 실행한다 |  
| `--build` | Dockerfile을 다시 빌드한다 |

<br>

### 🟡 기존 agent-linux 컨테이너가 이미 있으면

이미 같은 이름의 컨테이너가 있으면 compose 실행이 실패할 수 있다.

확인한다.

```bash
docker ps -a --filter name=agent-linux
```

| 명령어 | 쉬운 뜻 |
| --- | --- |
| `docker ps -a` | 실행 중이거나 멈춘 컨테이너를 모두 본다 |
| `--filter name=agent-linux` | 이름에 `agent-linux`가 들어간 컨테이너만 본다 |

기존 컨테이너를 지우고 새로 만들려면 아래 명령어를 실행한다.

```bash
docker compose -f docker/docker-compose.yml down
```

그 다음 다시 실행한다.

```bash
docker compose -f docker/docker-compose.yml up -d --build
```

주의:

- `down`은 compose로 만든 `agent-linux` 컨테이너를 중지하고 제거한다.
- 컨테이너 안에서만 만든 임시 파일은 사라질 수 있다.
- 다시 만들 수 있는 환경인지 확인한 뒤 실행한다.

<br>

### 🟡 컨테이너 접속

```bash
docker exec -it agent-linux bash  
```

| 명령어 조각 | 쉬운 뜻 |  
| --- | --- |
| `docker exec` | 실행 중인 컨테이너 안에서 명령어를 실행한다 |  
| `-it` | 사람이 직접 입력할 수 있는 터미널로 접속한다 |  
| `agent-linux` | 접속할 컨테이너 이름이다 |  
| `bash` | bash shell을 실행한다 |  

<br><br>

## 🟢 5. 검증 방법  

### 🟡 컨테이너 상태 확인  

```bash
docker ps  
```

| 명령어 | 확인하려는 것 |  
| --- | --- |
| `docker ps` | `agent-linux` 컨테이너가 실행 중인지 확인한다 |  

<br>

### 🟡 SSH 설정 확인  

컨테이너 안에서 실행한다.  

```bash
grep -E '^(Port|PermitRootLogin)' /etc/ssh/sshd_config  
ss -tulnp | grep 20022  
```

성공 기준:  

```text
Port 20022  
PermitRootLogin no  
```

그리고 `20022` 포트가 `LISTEN` 상태여야 한다.  

<br>

### 🟡 agent-app 실행 확인  

컨테이너 안에서 실행한다.  

```bash
pgrep -af agent-app  
ss -tulnp | grep 15034  
```

성공 기준:  

| 확인 | 성공 기준 |  
| --- | --- |
| `pgrep -af agent-app` | `agent-app` 프로세스가 보여야 한다 |  
| `ss -tulnp \| grep 15034` | `0.0.0.0:15034`가 `LISTEN` 상태여야 한다 |  

<br>

### 🟡 monitor.sh 확인  

컨테이너 안에서 실행한다.  

```bash
/home/agent-admin/agent-app/bin/monitor.sh  
tail -n 5 /var/log/agent-app/monitor.log  
```

성공 기준:  

```text
Checking process 'agent-app'... [OK]  
Checking port 15034... [OK]  
```

그리고 `monitor.log`에 새 줄이 생겨야 한다.  

<br>

### 🟡 cron 확인  

컨테이너 안에서 실행한다.  

```bash
su - agent-admin  
crontab -l  
```

성공 기준:  

```text
* * * * * . /etc/profile.d/agent-env.sh; /home/agent-admin/agent-app/bin/monitor.sh >> /var/log/agent-app/cron.log 2>&1  
```

<br>

### 🟡 report.sh 확인  

컨테이너 안에서 실행한다.  

```bash
/home/agent-admin/agent-app/bin/report.sh  
```

성공 기준:  

```text
====== MONITOR SUMMARY REPORT ======  
```

<br>

### 🟡 archive_logs.sh 확인  

컨테이너 안에서 실행한다.  

```bash
/home/agent-admin/agent-app/bin/archive_logs.sh  
```

성공 기준:  

```text
[INFO] no log files older than 7 days  
```

또는 오래된 테스트 로그가 있으면 `[OK] archived:`가 출력된다.  

<br><br>

## 🟢 6. SSH 접속 방법  

Mac에서 실행한다.  

```bash
ssh agent-admin@localhost -p 20022  
```

| 항목 | 값 |  
| --- | --- |
| 사용자 | `agent-admin` |  
| 포트 | `20022` |  
| 초기 비밀번호 | `agent1234` |  

주의:  

- 이 비밀번호는 로컬 실습용이다.  
- 공개 서버나 실제 운영 환경에서는 절대 그대로 쓰면 안 된다.  

<br><br>

## 🟢 7. 중지와 삭제  

### 🟡 컨테이너 중지  

```bash
docker compose -f docker/docker-compose.yml down  
```

| 명령어 | 쉬운 뜻 |  
| --- | --- |
| `docker compose -f docker/docker-compose.yml down` | compose로 만든 컨테이너를 중지하고 제거한다 |  

<br>

### 🟡 이미지까지 다시 만들고 싶을 때  

```bash
docker compose -f docker/docker-compose.yml up -d --build  
```

이미 Dockerfile이나 scripts 내용을 고친 뒤 다시 반영하고 싶으면 이 명령어를 사용한다.  

<br><br>

## 🟢 8. 중요한 주의사항  

| 주의사항 | 이유 |  
| --- | --- |
| 이 구성은 실습 재현용이다 | 실제 운영 서버 보안 수준이 아니다 |  
| 초기 비밀번호 `agent1234`를 공개 운영에 쓰면 안 된다 | 누구나 추측할 수 있는 비밀번호다 |  
| UFW는 Docker 환경에서 host 방화벽과 다르게 동작할 수 있다 | 컨테이너 내부 네트워크와 host 네트워크가 분리되어 있기 때문이다 |  
| `agent-app`은 repo 루트에 있어야 한다 | Dockerfile이 `COPY agent-app ...`으로 파일을 복사하기 때문이다 |  
| Apple Silicon Mac에서는 `platform: linux/amd64`가 필요하다 | 제공된 `agent-app`이 x86_64 Linux 실행 파일이기 때문이다 |  
