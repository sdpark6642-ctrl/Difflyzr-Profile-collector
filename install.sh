#!/bin/bash
set -e

# 서버 IP/포트는 환경변수로 오버라이드 가능 (기본값: config_agent.py SERVER_HOST/SERVER_PORT)
SERVER_HOST="${DIFFLYZR_SERVER_HOST:-172.26.81.247}"
SERVER_PORT="${DIFFLYZR_SERVER_PORT:-18917}"
BASE_URL="http://${SERVER_HOST}:${SERVER_PORT}"

mkdir -p /opt/Difflyzr/bin
mkdir -p /opt/Difflyzr/conf
mkdir -p /opt/Difflyzr/log

# curl 공통 옵션
CURL_OPTS="--silent --insecure --retry 5 --retry-delay 3 --retry-connrefused"

curl $CURL_OPTS -o /opt/Difflyzr/bin/collector.sh  ${BASE_URL}/agent_deploy/collector.sh
curl $CURL_OPTS -o /opt/Difflyzr/conf/agent.conf ${BASE_URL}/agent_deploy/agent.conf
curl $CURL_OPTS -o /opt/Difflyzr/conf/token.conf ${BASE_URL}/agent_deploy/token.conf
curl $CURL_OPTS -o /opt/Difflyzr/conf/.keyfile ${BASE_URL}/agent_deploy/.keyfile

chmod +x /opt/Difflyzr/bin/*

echo "설치 완료"

#agent 버전 기록
/opt/Difflyzr/bin/collector.sh --version > /opt/Difflyzr/conf/version
chmod -R 600 /opt/Difflyzr/conf/

#echo "version"
/opt/Difflyzr/bin/collector.sh --version || echo "version (버전 명령 없음)"

#agent 실행 (백그라운드 분리 — curl | bash 파이프 블로킹 방지)
nohup /opt/Difflyzr/bin/collector.sh > /dev/null 2>&1 &

echo
echo "crontab > Difflyzr 설정이 필요합니다"
echo
echo "crontab -e > 실행"
echo "#Difflyzr Agent config > line 추가"
echo "30 5 * * * /opt/Difflyzr/bin/collector.sh > line 추가"
