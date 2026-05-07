#!/bin/bash
#################### v1.3.8 ####################
# 1. v1.3.7 기반 유지
# 2. PACKAGE_UPDATES: 최근 31일간의 이력 수집 로직 개선
#    - APT: 압축 로그(.gz) 포함 날짜 필터링
#    - YUM: 기간 지정(31일 전..오늘) 기능 활용
################################################
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# 표준 출력 필터링
exec > >(grep -vE '^(OK|OKOKOK)$')

# 환경 설정 로드
source /opt/Difflyzr/conf/agent.conf

# ========== 1. hostname 해시 기반 실행 딜레이 ==========
# servers.json 호출 없이 hostname 에서 결정론적으로 딜레이 계산
# 같은 hostname 은 항상 같은 딜레이 → 재실행해도 동일 타이밍 유지
if [[ "$NO_DELAY" != "true" ]]; then
    DELAY=$(( $(echo "$HOSTNAME" | cksum | cut -d' ' -f1) % ${RANDOM_DELAY_MAX:-60} ))
    sleep $DELAY
fi
CURRENT_DATETIME=$(date "+%Y-%m-%d %H:%M:%S")

# ========== 2. 올드 버전 보고 및 설치 체크 로직 ==========

# 현재 버전 보고 (JSON)
curl $CURL_RETRY_OPTS -X POST -H "Authorization: $TOKEN" -H "Content-Type: application/json" \
     -d "{\"hostname\": \"$HOSTNAME\", \"version\": \"$CURRENT_VERSION\"}" "$REPORT_VERSION_URL" > /dev/null

# 설치 필요 여부 확인 (서버 응답: INSTALL 또는 SKIP)
DEPLOY_FLAG=$(curl $CURL_RETRY_OPTS -H "X-Server-Hostname: ${HOSTNAME}" -H "Authorization: $TOKEN" "$CHECK_URL")

if [ "$DEPLOY_FLAG" == "INSTALL" ]; then
    echo "설치 명령 수신됨 (INSTALL) → install 실행 중..."
    curl $CURL_RETRY_OPTS "$INSTALL_SCRIPT_URL" | bash

    # 설치 완료 보고
    curl $CURL_RETRY_OPTS -X POST -H "Authorization: $TOKEN" -H "Content-Type: application/json" \
         -d "{\"hostname\": \"$HOSTNAME\", \"status\": \"DONE\", \"version\": \"$AGENT_VERSION\"}" "$REPORT_INSTALL_URL" > /dev/null

    # 설치 후 버전 파일 재로드
    [ -f "$VERSION_FILE" ] && CURRENT_VERSION=$(cat "$VERSION_FILE")
fi

# ========== 3. 섹션 구분자를 포함한 데이터 수집 (개선 버전) ==========
_DIV_HEAVY="============================================================"
_DIV_LIGHT="------------------------------------------------------------"

declare -A _SEC_LABELS=(
    [REPORT_HEADER]="REPORT HEADER" [OS_VERSION]="OS VERSION AND KERNEL" [NETWORK]="NETWORK INFO (IP/GW/DNS)"
    [IPMI]="HARDWARE AND IPMI" [USERS]="USER ACCOUNTS" [PASSWORD_POLICY]="PASSWORD POLICY"
    [FSTAB]="FSTAB CONFIGURATION" [DISK_MEMORY]="DISK AND MEMORY USAGE" [FIREWALL]="FIREWALL STATUS"
    [PROXY]="PROXY SETTINGS" [CRONTAB]="CRONTAB TASKS" [NTP]="NTP SYNCHRONIZATION"
    [TIME]="TIMEZONE AND DATE" [PACKAGE_UPDATES]="RECENT PACKAGE UPDATES (31 DAYS)"
    [PACKAGES]="INSTALLED PACKAGES" [ACCESS_LOG]="ACCESS LOG (YESTERDAY)" [PROCESSES]="TOP PROCESSES BY MEMORY"
    [PORTS]="LISTENING PORTS" [SYSLOG]="SYSTEM CRITICAL LOGS" [REPORT_FOOTER]="REPORT FOOTER"
)

_SEC_BEGIN() {
    local name="$1"
    local label="${_SEC_LABELS[$name]:-$name}"
    echo -e "\n$_DIV_HEAVY\nSECTION: $label\nDATA_START|KEY:${name}|TS:$(date "+%Y-%m-%d %H:%M:%S")|HOST:${HOSTNAME}\n$_DIV_LIGHT"
}

_SEC_END() {
    echo -e "$_DIV_LIGHT\nDATA_END|KEY:${1}"
}

{
    _SEC_BEGIN "REPORT_HEADER"
    echo "AGENT_VERSION=$AGENT_VERSION"; echo "COLLECT_START=$CURRENT_DATETIME"; echo "HOSTNAME=$HOSTNAME"
    _SEC_END "REPORT_HEADER"

    _SEC_BEGIN "OS_VERSION"
    [ -f /etc/os-release ] && (. /etc/os-release; echo "OS_NAME: $PRETTY_NAME"; echo "KERNEL: $(uname -r)")
    _SEC_END "OS_VERSION"

    _SEC_BEGIN "NETWORK"
    /sbin/ip -o -4 addr show up | awk '{print $2, $4}' | sort
    echo "Gateway: $(/sbin/ip route | grep default | awk '{print $3}')"
    grep "^nameserver" /etc/resolv.conf | sort
    _SEC_END "NETWORK"

    _SEC_BEGIN "IPMI"
    if grep -qi hypervisor /proc/cpuinfo || systemd-detect-virt --quiet; then
        echo "DEVICE_TYPE: VM ($(systemd-detect-virt))"; dmidecode -s system-uuid 2>/dev/null
    else
        echo "DEVICE_TYPE: BAREMETAL"
        ipmitool lan print 1 2>/dev/null | grep -E "IP Address|Subnet Mask|Default Gateway IP"
        ipmitool fru 2>/dev/null | grep -E "Board Mfg|Product|Serial"
    fi
    _SEC_END "IPMI"

    _SEC_BEGIN "USERS"
    cut -d: -f1 /etc/passwd | sort
    _SEC_END "USERS"

    _SEC_BEGIN "PASSWORD_POLICY"
    for user in root $(awk -F: '$3 >= 1000 {print $1}' /etc/passwd | sort); do
        echo "--- User: $user ---"; chage -l "$user" 2>/dev/null | grep -v "Password boundary"
    done
    _SEC_END "PASSWORD_POLICY"

    _SEC_BEGIN "FSTAB"
    grep -vE '^(#|$)' /etc/fstab | sort
    _SEC_END "FSTAB"

    _SEC_BEGIN "DISK_MEMORY"
    echo "[Memory]"; free -h; echo "[Disk]"; df -h -x tmpfs -x devtmpfs --total
    _SEC_END "DISK_MEMORY"

    _SEC_BEGIN "FIREWALL"
    if systemctl is-active firewalld &>/dev/null; then firewall-cmd --list-all
    elif command -v iptables &>/dev/null; then iptables -L -n -v; fi
    _SEC_END "FIREWALL"

    _SEC_BEGIN "PROXY"
    env | grep -i proxy | sort || echo "No proxy env"
    _SEC_END "PROXY"

    _SEC_BEGIN "CRONTAB"
    for user in $(cut -f1 -d: /etc/passwd | sort); do
        res=$(crontab -l -u "$user" 2>/dev/null | grep -vE '^#|^$')
        [ ! -z "$res" ] && echo "[$user]" && echo "$res"
    done
    _SEC_END "CRONTAB"

    _SEC_BEGIN "NTP"
    if systemctl is-active chronyd &>/dev/null; then chronyc -n sources
    elif systemctl is-active ntpd &>/dev/null; then ntpq -pn; fi
    _SEC_END "NTP"

    _SEC_BEGIN "TIME"
    timedatectl | grep -E "Local time|Time zone|NTP service"
    _SEC_END "TIME"

    _SEC_BEGIN "PACKAGE_UPDATES"
    # 31일 전 날짜 계산
    START_DATE_31=$(date -d "31 days ago" "+%Y-%m-%d")

    if command -v yum &> /dev/null; then
        # RHEL 계열: 전체 history 가져온 뒤 날짜(3번째 컬럼) 기준 awk 필터링
        # yum history list는 날짜 범위 인자를 지원하지 않으므로 직접 파싱
        # RHEL 계열: yum history는 이미 최신순 출력, 형식: YYYY-MM-DD HH:MM
        echo "--- YUM History (Since $START_DATE_31) ---"
        yum history 2>/dev/null | awk -F'|' -v sd="$START_DATE_31" '
            NF < 3 || /Date and time/ { next }
            {
                cmd = $2; date = $3
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", cmd)
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", date)
                if (length(date) >= 10 && substr(date,1,10) >= sd) {
                    print "Start-Date: " date
                    print "Commandline: " cmd
                    print ""
                }
            }
        ' | head -n 300
    elif command -v apt &> /dev/null; then
        # Ubuntu/Debian 계열: 최신순 역순 출력, 형식 통일 YYYY-MM-DD HH:MM
        echo "--- APT History (Since $START_DATE_31) ---"
        find /var/log/apt/ -name "history.log*" | sort -V | xargs zcat -f 2>/dev/null | awk -v sd="$START_DATE_31" '
            $1 == "Start-Date:" {
                if ($2 >= sd) {
                    split($3, t, ":")
                    cur = "Start-Date: " $2 " " t[1] ":" t[2]
                    in_entry = 1
                } else {
                    in_entry = 0
                }
                next
            }
            in_entry && $1 == "Commandline:" {
                entries[n++] = cur "\n" $0 "\n"
                in_entry = 0
            }
            END {
                for (i = n-1; i >= 0; i--) printf "%s\n", entries[i]
            }
        ' | head -n 300
    elif command -v dnf &> /dev/null; then
        # RHEL 8+/Fedora: dnf history는 이미 최신순 출력, 형식: YYYY-MM-DD HH:MM
        echo "--- DNF History (Since $START_DATE_31) ---"
        dnf history 2>/dev/null | awk -F'|' -v sd="$START_DATE_31" '
            NF < 3 || /Date and time/ { next }
            {
                cmd = $2; date = $3
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", cmd)
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", date)
                if (length(date) >= 10 && substr(date,1,10) >= sd) {
                    print "Start-Date: " date
                    print "Commandline: " cmd
                    print ""
                }
            }
        ' | head -n 300
    elif command -v zypper &> /dev/null; then
        # openSUSE/SLES: 최신순 역순 출력, 형식 통일 YYYY-MM-DD HH:MM
        echo "--- Zypper History (Since $START_DATE_31) ---"
        grep '^#' /var/log/zypp/history 2>/dev/null | awk -v sd="$START_DATE_31" '
            {
                date = $2
                if (date >= sd) {
                    split($3, t, ":")
                    cmd = ""
                    for (i = 4; i <= NF; i++) cmd = cmd (i == 4 ? "" : " ") $i
                    entries[n++] = "Start-Date: " date " " t[1] ":" t[2] "\nCommandline: " cmd "\n"
                }
            }
            END {
                for (i = n-1; i >= 0; i--) printf "%s\n", entries[i]
            }
        ' | head -n 300
    elif command -v pacman &> /dev/null; then
        # Arch Linux: 최신순 역순 출력, 형식 통일 YYYY-MM-DD HH:MM
        echo "--- Pacman History (Since $START_DATE_31) ---"
        grep '\[PACMAN\].*Running' /var/log/pacman.log 2>/dev/null | awk -v sd="$START_DATE_31" '
            {
                # [2026-04-14T10:39:05+0000] [PACMAN] Running 'pacman -Syu'
                datetime = substr($1, 2, 19)
                gsub("T", " ", datetime)
                date = substr(datetime, 1, 10)
                if (date >= sd) {
                    split(datetime, dt, " ")
                    split(dt[2], t, ":")
                    cmd = ""
                    for (i = 3; i <= NF; i++) cmd = cmd (i == 3 ? "" : " ") $i
                    sub(/^Running /, "", cmd)
                    entries[n++] = "Start-Date: " dt[1] " " t[1] ":" t[2] "\nCommandline: " cmd "\n"
                }
            }
            END {
                for (i = n-1; i >= 0; i--) printf "%s\n", entries[i]
            }
        ' | head -n 300
    elif command -v apk &> /dev/null; then
        # Alpine Linux: 최신순 역순 출력, 형식 통일 YYYY-MM-DD HH:MM
        echo "--- APK History (Since $START_DATE_31) ---"
        find /var/log/ -maxdepth 1 -name "apk*.log" 2>/dev/null | sort | xargs cat 2>/dev/null | awk -v sd="$START_DATE_31" '
            /^[0-9]{4}-[0-9]{2}-[0-9]{2}/ {
                date = substr($1, 1, 10)
                if (date >= sd) {
                    split($2, t, ":")
                    cmd = ""
                    for (i = 3; i <= NF; i++) cmd = cmd (i == 3 ? "" : " ") $i
                    entries[n++] = "Start-Date: " $1 " " t[1] ":" t[2] "\nCommandline: " cmd "\n"
                }
            }
            END {
                for (i = n-1; i >= 0; i--) printf "%s\n", entries[i]
            }
        ' | head -n 300
    fi
    _SEC_END "PACKAGE_UPDATES"

    _SEC_BEGIN "PACKAGES"
    if command -v rpm &> /dev/null; then rpm -qa --queryformat "%{NAME}|%{VERSION}|%{RELEASE}\n" | sort
    elif command -v dpkg-query &> /dev/null; then dpkg-query -W -f='${Package}|${Version}\n' | sort; fi
    _SEC_END "PACKAGES"

    _SEC_BEGIN "ACCESS_LOG"
    last -F -n 20 | grep "$(date -d 'yesterday' '+%b %e')" || echo "No logins"
    _SEC_END "ACCESS_LOG"

    _SEC_BEGIN "PROCESSES"
    ps aux --sort=-%mem | head -n 20
    _SEC_END "PROCESSES"

    _SEC_BEGIN "PORTS"
    ss -tulpn 2>/dev/null | sort || netstat -tulpn 2>/dev/null | sort
    _SEC_END "PORTS"

    _SEC_BEGIN "SYSLOG"
    [ -f /var/log/syslog ] && LP="/var/log/syslog" || LP="/var/log/messages"
    grep -aEi "error|fail|fault|critical" "$LP" | tail -n 50
    _SEC_END "SYSLOG"

    _SEC_BEGIN "REPORT_FOOTER"
    echo "COLLECT_END=$(date "+%Y-%m-%d %H:%M:%S")"
    _SEC_END "REPORT_FOOTER"
} > "$LOG_FILE"

# ========== 4. 로그 업로드 및 최종 완료 보고 ==========
echo "Profile collected: $LOG_FILE"

COUNT=0; UPLOAD_SUCCESS=false
while [ $COUNT -lt $MAX_RETRIES ]; do
    HTTP_CODE=$(curl -s --insecure -F "file=@${LOG_FILE}" -H "X-Server-Hostname: ${HOSTNAME}" \
         -H "Authorization: ${TOKEN}" -w "%{http_code}" -o /dev/null "${UPLOAD_URL}/${HOSTNAME}")
    if [ "$HTTP_CODE" -eq 200 ]; then UPLOAD_SUCCESS=true; break;
    else COUNT=$((COUNT + 1)); sleep $RETRY_DELAY; fi
done

if [ "$UPLOAD_SUCCESS" = true ]; then
    echo "$AGENT_VERSION" > "$VERSION_FILE"
    curl $CURL_RETRY_OPTS -X POST -H "Authorization: $TOKEN" -H "Content-Type: application/json" \
         -d "{\"hostname\": \"$HOSTNAME\", \"status\": \"DONE\"}" "$REPORT_INSTALL_URL" > /dev/null
else
    echo "Upload Failed."
fi
