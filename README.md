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
| `agent.conf` | 서버 접속 정보 설정 |
| `token.conf` | 인증 토큰 |
| `account.sh` | 계정 관련 보조 스크립트 |
| `node-exporter-install.sh` | Prometheus node_exporter 설치 스크립트 |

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

## 동작 방식

1. 설치 시 `collector.sh`, `agent.conf`, `token.conf` 를 Difflyzr 서버에서 다운로드
2. cron 실행 시 hostname 기반 랜덤 딜레이 후 수집 시작 (동시 접속 분산)
3. 현재 에이전트 버전을 서버에 보고
4. 서버로부터 업데이트 필요 여부 확인 후 자동 업데이트
5. 수집한 프로파일 데이터를 Bearer 토큰 인증으로 서버에 업로드

## 요구사항

- bash
- curl
- 지원 OS: Ubuntu / Debian / RHEL / Rocky Linux / CentOS

## 관련 저장소

- [Difflyzr](https://github.com/coolcho89/Difflyzr) — 서버 플릿 모니터링 웹 서비스
