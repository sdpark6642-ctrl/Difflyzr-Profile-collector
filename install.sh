#!/bin/bash
set -e

mkdir -p /opt/Difflyzr/bin
mkdir -p /opt/Difflyzr/conf
mkdir -p /opt/Difflyzr/log

# curl 공통 옵션
CURL_OPTS="--silent --insecure --retry 5 --retry-delay 3 --retry-connrefused"

curl $CURL_OPTS -o /opt/Difflyzr/bin/collector.sh  http://172.29.71.210:18917/agent_deploy/collector.sh
curl $CURL_OPTS -o /opt/Difflyzr/conf/agent.conf http://172.29.71.210:18917/agent_deploy/agent.conf
curl $CURL_OPTS -o /opt/Difflyzr/conf/token.conf http://172.29.71.210:18917/agent_deploy/token.conf
curl $CURL_OPTS -o /opt/Difflyzr/conf/.keyfile http://172.29.71.210:18917/agent_deploy/.keyfile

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
