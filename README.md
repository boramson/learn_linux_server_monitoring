# 🟩 시스템 관제 자동화 스크립트 개발  

## 🟢 프로젝트 한 줄 요약  

`agent-app`이라는 서버 프로그램을 Docker Ubuntu 환경에서 안전하게 실행하고, `monitor.sh`와 `cron`으로 상태를 자동 감시해 로그로 남기는 실습 프로젝트다.  


<br><br>

## 🟢 최종 제출 산출물  

| 산출물 | 경로 |  
| --- | --- |
| 요구사항 수행 내역서 | `docs/요구사항_수행_내역서.md` |  
| 기본 자동화 스크립트 | `scripts/monitor.sh` |  
| 보너스 리포트 스크립트 | `scripts/report.sh` |  
| 보너스 로그 보존 스크립트 | `scripts/archive_logs.sh` |  
| Docker 재구축 파일 | `docker/Dockerfile`, `docker/docker-compose.yml` |  



<br><br>

## 🟢 핵심 목표  

- SSH 포트를 `20022`로 변경한다.  
- root 원격 SSH 접속을 차단한다.  
- UFW 방화벽을 활성화하고 `20022/tcp`, `15034/tcp`만 허용한다.  
- `agent-admin`, `agent-dev`, `agent-test` 계정과 `agent-common`, `agent-core` 그룹을 구성한다.  
- 디렉토리 권한을 `chown`, `chmod`, ACL로 제한한다.  
- 제공 실행 파일 `agent-app`을 일반 계정으로 실행한다.  
- `monitor.sh`로 프로세스, 포트, CPU, MEM, DISK 상태를 확인한다.  
- `/var/log/agent-app/monitor.log`에 지정 포맷으로 로그를 누적한다.  
- cron으로 `monitor.sh`를 매분 자동 실행한다.  
- 보너스로 `report.sh`, `archive_logs.sh`를 구현한다.  

<br><br>

## 🟢 프로젝트 구조  

| 경로 | 역할 |  
| --- | --- |
| `agent-app` | 감시 대상 서버 실행 파일 |  
| `scripts/monitor.sh` | 시스템 상태 확인 및 로그 기록 스크립트 |  
| `scripts/report.sh` | `monitor.log` 요약 리포트 생성 스크립트 |  
| `scripts/archive_logs.sh` | 오래된 로그 압축, 아카이브, 삭제 스크립트 |  
| `docker/Dockerfile` | 실습 환경 Docker image 생성 파일 |  
| `docker/docker-compose.yml` | Docker 컨테이너 실행 설정 |  
| `docker/scripts/` | Docker 이미지 안으로 복사되는 스크립트 |  
| `docker/Docker_환경_재구축_가이드.md` | Docker 재구축 설명 문서 |  
| `docs/requirement.md` | 과제 요구사항 원문 |  
| `docs/요구사항_수행_내역서.md` | 제출용 요구사항 수행 내역서 |  
| `.practice/` | 단계별 실습 학습 문서 |  
| `.record/` | 작업 기록 문서 |  

<br><br>

## 🟢 실행 방법  

### 🟡 Docker Compose로 재구축  

`Dockerfile`은 직접 실행하지 않는다.  

아래 compose 명령어 하나가 `Dockerfile` 빌드와 컨테이너 실행을 같이 처리한다.  

```bash
docker compose -f docker/docker-compose.yml up -d --build  
```

<br>

### 🟡 컨테이너 접속  

```bash
docker exec -it agent-linux bash  
```

<br>

### 🟡 컨테이너 중지  

```bash
docker compose -f docker/docker-compose.yml down  
```

<br><br>

## 🟢 주요 검증 명령어  

### 🟡 SSH 설정 확인  

```bash
grep -E '^(Port|PermitRootLogin)' /etc/ssh/sshd_config  
ss -tulnp | grep 20022  
```

성공 기준:  

```text
Port 20022  
PermitRootLogin no  
```

<br>

### 🟡 agent-app 확인  

```bash
pgrep -af agent-app  
ss -tulnp | grep 15034  
```

성공 기준:  

```text
agent-app 프로세스가 보인다.  
0.0.0.0:15034가 LISTEN 상태다.  
```

<br>

### 🟡 monitor.sh 확인  

```bash
/home/agent-admin/agent-app/bin/monitor.sh  
tail -n 5 /var/log/agent-app/monitor.log  
```

성공 기준:  

```text
Checking process 'agent-app'... [OK]  
Checking port 15034... [OK]  
```

<br>

### 🟡 cron 확인  

```bash
su - agent-admin  
crontab -l  
```

성공 기준:  

```text
* * * * * ... monitor.sh ...  
```

<br><br>

## 🟢 스크립트 요약  

### 🟡 monitor.sh  

| 기능 | 설명 |  
| --- | --- |
| 프로세스 확인 | `pgrep -f agent-app`으로 앱 실행 여부 확인 |  
| 포트 확인 | `ss`로 `15034` LISTEN 상태 확인 |  
| 실패 처리 | 프로세스 또는 포트 실패 시 `exit 1` |  
| 방화벽 확인 | UFW/firewalld 활성 상태 확인 |  
| 리소스 수집 | CPU, MEM, DISK 사용률 수집 |  
| 로그 기록 | `[YYYY-MM-DD HH:MM:SS] PID:... CPU:... MEM:... DISK_USED:...` 형식으로 기록 |  
| 용량 관리 | 10MB 초과 시 `monitor.log.10` 삭제 후 백업 파일을 한 칸씩 밀어 최대 10개 유지 |  

<br>

### 🟡 report.sh  

`monitor.log`를 분석해 CPU/MEM/DISK 평균, 최대, 최소, 샘플 수를 출력한다.  

```bash
scripts/report.sh  
```

시간 구간 분석도 가능하다.  

```bash
scripts/report.sh "2026-05-17 08:11:00" "2026-05-17 08:12:59"  
```

<br>

### 🟡 archive_logs.sh  

오래된 로그를 압축하고 아카이브하며, 오래된 압축 파일을 삭제한다.  

| 정책 | 내용 |  
| --- | --- |
| 7일 경과 로그 | `.log` 파일을 `.gz`로 압축 |  
| 아카이브 경로 | `/var/log/monitor/agent-app/archive/` |  
| 30일 경과 아카이브 | `.gz` 파일 삭제 |  

<br><br>

## 🟢 학습 문서 순서  

`.practice` 폴더의 주요 문서는 아래 순서로 보면 된다.  

| 순서 | 문서 |  
| --- | --- |
| 02 | 개요, 용어, 성공 기준 |  
| 03 | `agent-app` 파일 먼저 파악 |  
| 04 | Docker 실습 환경 준비 |  
| 05 | SSH 설정 |  
| 06 | UFW 방화벽 설정 |  
| 07 | 계정, 그룹, 권한 체계 |  
| 08 | 디렉토리 권한, ACL |  
| 09 | 키 파일 생성 |  
| 10 | 환경 변수 설정 |  
| 11 | `agent-app` 실행 |  
| 12 | `monitor.sh` 만들기 |  
| 13 | `monitor.sh` 직접 실행 |  
| 14 | cron 자동 실행 등록 |  
| 15 | 보너스 `report.sh` |  
| 16 | 보너스 로그 보존 정책 |  
| 17 | 제출용 증거 수집 |  
| 18 | 자주 나는 오류와 최종 점검표 |  
| 19 | 평가문항 대비 설명 정리 |  

<br><br>

## 🟢 주의사항  

- 이 프로젝트는 실습용이다.  
- Dockerfile 안의 초기 비밀번호 `agent1234`는 실제 운영 환경에서 사용하면 안 된다.  
- `agent-app`은 repo 루트에 있어야 Docker 빌드가 성공한다.  
- Apple Silicon Mac에서는 `linux/amd64` 플랫폼 지정이 필요하다.  
- UFW는 Docker 내부 방화벽이므로 host 방화벽과 동작 범위가 다르다.  

