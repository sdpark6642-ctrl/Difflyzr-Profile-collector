#!/bin/bash

# 1. 파라미터 체크 및 기본값 설정
# 첫 번째 인자가 없으면 /opt/Difflyzr를 기본값으로 사용 (통일성 강화)
dir=${1:-/opt/Difflyzr}
port=${2:-9100}

echo "------------------------------------------"
echo "Target Directory : $dir"
echo "Target Port      : $port"
echo "------------------------------------------"

# 2. 디렉토리 생성 및 이동 (VM/BM 권한 고려)
# /opt 하위는 root 권한이 필요할 수 있으므로 sudo 사용 권장
sudo mkdir -p $dir/apps/node-exporter/
sudo chown -R $USER:$USER $dir  # 현재 사용자에게 권한 부여 (실행 및 쓰기용)
cd $dir/apps/node-exporter/

# 3. 파일 다운로드 및 압축 해제
echo "Downloading Node Exporter..."
SERVER_HOST="${DIFFLYZR_SERVER_HOST:-172.26.81.247}"
SERVER_PORT="${DIFFLYZR_SERVER_PORT:-18917}"
curl -L http://${SERVER_HOST}:${SERVER_PORT}/agent_deploy/node_exporter-1.10.2.linux-amd64.tar.gz -O
tar xf node_exporter-1.10.2.linux-amd64.tar.gz

# 파일 이동 (기존 경로 구조 유지)
mv node_exporter-1.10.2.linux-amd64/node_exporter $dir/apps/node_exporter
rm -rf node_exporter-1.10.2.linux-amd64*

# 4. 환경 감지 (Docker vs VM/BM)
IS_DOCKER=false
if [ -f /.dockerenv ] || grep -q 'docker' /proc/1/cgroup; then
    IS_DOCKER=true
    echo ">> Detected Environment: Docker Container"
else
    echo ">> Detected Environment: VM/Bare-Metal"
fi

# 5. 실행 로직 분기
if [ "$IS_DOCKER" = true ]; then
    # [도커 환경] 직접 실행 (백그라운드)
    echo "Starting Node Exporter in background (nohup)..."
    nohup $dir/apps/node_exporter --web.listen-address=:$port \
        --collector.filesystem.ignored-mount-points="^/(dev|proc|sys|var/lib/containerd/.+|var/lib/docker/.+)($|/)" \
        --collector.filesystem.ignored-fs-types="^(autofs|binfmt_misc|bpf|cgroup2?|configfs|debugfs|devpts|devtmpfs|fusectl|hugetlbfs|iso9660|mqueue|nsfs|overlay|proc|procfs|pstore|rpc_pipefs|securityfs|selinuxfs|squashfs|sysfs|tracefs)$" \
        --collector.tcpstat --collector.textfile.directory=$dir/apps/node-exporter > $dir/apps/node-exporter/node_exporter.log 2>&1 &
else
    # [VM/BM 환경] Systemd 서비스 등록
    echo "Registering Systemd Service..."
    cat << EOF > node_exporter.service
[Unit]
Description=Node Exporter (Difflyzr)
After=network.target

[Service]
Type=simple
ExecStart=$dir/apps/node_exporter --web.listen-address=:$port --collector.filesystem.ignored-mount-points="^/(dev|proc|sys|var/lib/containerd/.+|var/lib/docker/.+)($|/)" --collector.filesystem.ignored-fs-types="^(autofs|binfmt_misc|bpf|cgroup2?|configfs|debugfs|devpts|devtmpfs|fusectl|hugetlbfs|iso9660|mqueue|nsfs|overlay|proc|procfs|pstore|rpc_pipefs|securityfs|selinuxfs|squashfs|sysfs|tracefs)$" --collector.tcpstat --collector.textfile.directory=$dir/apps/node-exporter
Restart=on-failure
RestartSec=20s

[Install]
WantedBy=multi-user.target
EOF
    sudo mv node_exporter.service /etc/systemd/system/node_exporter.service
    sudo systemctl daemon-reload
    sudo systemctl enable node_exporter
    sudo systemctl restart node_exporter
fi

# 6. 최종 확인
echo "Checking metrics..."
sleep 2
curl -s localhost:$port/metrics | head -n 10
