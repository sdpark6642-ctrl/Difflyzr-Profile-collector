> **[공지]** 설치용 번들 및 설치 스크립트 최신화 작업 진행 중입니다. 완료되는 대로 업데이트할 예정입니다.

# Difflyzr-Profile-collector

Linux 서버 프로파일 수집 에이전트. 대상 서버에 설치되어 시스템 정보를 주기적으로 수집하고 [Difflyzr](https://github.com/coolcho89/Difflyzr) 서버로 전송한다.

## 수집 항목

| 섹션 | 내용 |
|------|------|
| OS 버전 / 커널 | 배포판, 커널 버전 |
| 네트워크 | IP, 게이트웨이, DNS |
| 하드웨어 / IPMI | VM/BM 구분, IPMI LAN 정보, FRU (BM 한정) |
| 사용자 계정 | `/etc/passwd` 계정 목록 |
| 패스워드 정책 | 계정별 만료 정책 |
| 디스크 / 메모리 | 사용률 |
| fstab | 마운트 구성 |
| 방화벽 | 규칙 상태 |
| 프록시 | 환경 변수 설정 |
| crontab | 예약 작업 목록 |
| NTP | 동기화 상태 |
| 시간대 / 날짜 | 설정값 |
| 최근 패키지 업데이트 | 31일 이내 이력 (APT/YUM) |
| 설치된 패키지 | 전체 목록 |
| 접근 로그 | 전일 로그 |
| 상위 프로세스 | 메모리 사용 기준 |
| 수신 대기 포트 | 열린 포트 목록 |
| 시스템 크리티컬 로그 | syslog 필터 |

## 파일 구성

| 파일 | 설명 |
|------|------|
| `install.sh` | 에이전트 설치 스크립트 |
| `collector.sh` | 프로파일 수집 및 업로드 메인 스크립트 |
| `agent.conf` | 서버 접속 정보 및 에이전트 설정 |
| `account.sh` | 계정 관련 보조 스크립트 |
| `node-exporter-install.sh` | Prometheus node_exporter 설치 스크립트 |

## 설정 파일

### agent.conf

에이전트 동작에 필요한 환경변수를 정의한다. 설치 시 Difflyzr 서버에서 자동으로 다운로드된다.

주요 설정 항목:

| 항목 | 설명 |
|------|------|
| `AGENT_VERSION` | 현재 에이전트 버전 |
| `SERVER_HOST` | Difflyzr 서버 IP (환경변수 `DIFFLYZR_SERVER_HOST`로 오버라이드 가능) |
| `SERVER_PORT` | Difflyzr 서버 포트 (기본값: `18917`) |
| `RANDOM_DELAY_MAX` | cron 실행 시 최대 딜레이(초). hostname 해시 기반으로 분산 |
| `MAX_RETRIES` | 업로드 실패 시 재시도 횟수 |
| `RETRY_DELAY` | 재시도 간격(초) |

서버 IP를 변경해야 할 경우 환경변수로 오버라이드할 수 있다.

```bash
export DIFFLYZR_SERVER_HOST=192.168.0.100
/opt/Difflyzr/bin/collector.sh
```

### token.conf

Difflyzr 서버 인증에 사용하는 Bearer 토큰을 저장한다.

```
Bearer <your_token_here>
```

토큰은 Difflyzr 웹 UI의 설정 페이지에서 확인 및 변경할 수 있다. 파일 권한은 `600`으로 제한된다.

### git 제외 파일

아래 파일은 보안상 git에서 제외되며 Difflyzr 서버 배포 시 자동으로 제공된다.

| 파일 | 사유 |
|------|------|
| `token.conf` | 인증 토큰 |
| `.keyfile` | 암호화 키 |
| `*.tar.gz` | 바이너리 배포 파일 |

## 설치

Difflyzr 서버에서 배포 URL을 통해 설치한다.

```bash
curl -s http://<DIFFLYZR_SERVER>:<PORT>/agent_deploy/install.sh | bash
```

설치 후 crontab에 수집 주기를 등록한다.

```bash
crontab -e
# 아래 라인 추가
30 5 * * * /opt/Difflyzr/bin/collector.sh
```

설치 경로: `/opt/Difflyzr/`

```
/opt/Difflyzr/
  bin/collector.sh   # 수집 스크립트
  conf/agent.conf    # 서버 접속 설정
  conf/token.conf    # 인증 토큰
  conf/version       # 현재 에이전트 버전
  log/               # 수집 로그 (로컬 임시 저장)
```

## 동작 방식

1. 설치 시 `collector.sh`, `agent.conf`, `token.conf`를 Difflyzr 서버에서 다운로드
2. cron 실행 시 hostname 기반 랜덤 딜레이 후 수집 시작 (동시 접속 분산)
3. 현재 에이전트 버전을 서버에 보고
4. 서버로부터 업데이트 필요 여부 확인 후 자동 업데이트
5. 수집한 프로파일 데이터를 Bearer 토큰 인증으로 서버에 업로드

## 요구사항

- bash
- curl
- 지원 OS: Ubuntu / Debian / RHEL / Rocky Linux / CentOS

## 관련 저장소

- [Difflyzr](https://github.com/coolcho89/Difflyzr) — 서버 관리 웹 서비스
