#!/usr/bin/env bash
set -euo pipefail

# === 1. 門檻與參數設定 (符合驗收 2-1) ===
TARGET_PROC="cron"
DISK_TH=80
MEM_TH=80
LOAD100_TH=150

# 自動抓取腳本所在的資料夾絕對路徑（組員不管放哪裡都能直接執行）
BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOSTS_FILE="${BASE_DIR}/hosts.txt"
LOG_FILE="${BASE_DIR}/monitor.log"
CSV_FILE="${BASE_DIR}/monitor.csv"

# SSH 連線參數：不讀取標準輸入(-n)、不卡密碼詢問(BatchMode)、5秒超時(ConnectTimeout)
SSH_OPT="-n -o BatchMode=yes -o ConnectTimeout=5"

# 載入 Discord 設定（設定檔存在才載入，避免新環境缺少 discord.env 時直接中斷）
DISCORD_WEBHOOK="${DISCORD_WEBHOOK:-}"
if [ -f "${BASE_DIR}/discord.env" ]; then
    source "${BASE_DIR}/discord.env"
fi

send_discord(){
    local message="$1"
    # 未設定真實 Discord Webhook 網址，或系統未安裝 curl / jq 時直接略過，不中斷監控主流程
    if [[ ! "${DISCORD_WEBHOOK:-}" =~ ^https://(discord|discordapp)\.com/api/webhooks/[0-9]+/[A-Za-z0-9_-]+$ ]]; then
        return 0
    fi
    if ! command -v curl >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
        return 0
    fi
    curl -sS --max-time 10 -o /dev/null \
        -H "Content-Type: application/json" \
        -d "$(jq -n --arg content "$message" '{content:$content}')" \
        "$DISCORD_WEBHOOK" || true
}

# 檢查 hosts.txt 是否存在
if [ ! -f "$HOSTS_FILE" ]; then
    echo "錯誤：找不到主機清單 $HOSTS_FILE"
    exit 1
fi

# 寫入 CSV 標題列，檔案已存在就跳過 (符合驗收 2-5 與第 5 頁多機 CSV 格式)
[ -f "$CSV_FILE" ] || echo "timestamp,host,status,disk,mem,load100,proc_running" > "$CSV_FILE"

timestamp=$(date '+%F %T')

# 印出終端機總表表頭 (符合驗收 3-4)
printf "%-22s %-13s %-6s %-6s %-8s %-6s\n" "HOST" "STATUS" "DISK%" "MEM%" "LOAD100" "PROC"
echo "--------------------------------------------------------------------"

# === 2. 多機迴圈逐一檢查 (符合驗收 3-2, 3-3) ===
while read -r host || [[ -n "$host" ]]; do
    host="${host%$'\r'}"
    # 跳過空行與 # 開頭的註解
    [[ -z "$host" || "$host" == \#* ]] && continue

    # 透過 SSH 遠端取得 4 項系統指標 (符合驗收 1-1 ~ 1-5)
    if raw_data=$(ssh $SSH_OPT "$host" "
        d=\$(df / | tail -1 | awk '{print \$5}' | tr -d '%')
        m=\$(free | awk 'NR==2{printf \"%.0f\", \$3*100/\$2}')
        l=\$(awk '{printf \"%.0f\", \$1*100}' /proc/loadavg)
        if pgrep -x '$TARGET_PROC' > /dev/null; then p=1; else p=0; fi
        echo \"\$d \$m \$l \$p\"
    " 2>/dev/null); then
        
        read -r disk mem load100 proc_running <<< "$raw_data"

        # 狀態判斷：OK 或 WARNING (符合驗收 2-2)
        status="OK"
        reasons=()

        if [ "$disk" -gt "$DISK_TH" ]; then status="WARNING"; reasons+=("Disk:${disk}%>${DISK_TH}%"); fi
        if [ "$mem" -gt "$MEM_TH" ]; then status="WARNING"; reasons+=("Mem:${mem}%>${MEM_TH}%"); fi
        if [ "$load100" -gt "$LOAD100_TH" ]; then status="WARNING"; reasons+=("Load:${load100}>${LOAD100_TH}"); fi
        if [ "$proc_running" -eq 0 ]; then status="WARNING"; reasons+=("ProcDown"); fi

        reason_str="${reasons[*]:-Normal}"

        if [ "$status" = "WARNING" ]; then
            send_discord "多機監控告警
        主機：${host}
        狀態：${status}
        原因：${reason_str}
        磁碟：${disk}%
        記憶體：${mem}%
        Load100：${load100}
        程序：${proc_running}"
        fi

        # 輸出總表、附加寫入 Log 與 CSV (符合驗收 2-3, 2-4, 2-5, 3-4)
        printf "%-22s %-13s %-6s %-6s %-8s %-6s\n" "$host" "$status" "${disk}%" "${mem}%" "$load100" "$proc_running"
        echo "[$timestamp] [$host] [$status] disk=${disk}% mem=${mem}% load100=${load100} proc=${proc_running} (${reason_str})" >> "$LOG_FILE"
        echo "${timestamp},${host},${status},${disk},${mem},${load100},${proc_running}" >> "$CSV_FILE"

    else
        # 機器離線處理：標示 UNREACHABLE 且不卡住後續檢查 (符合驗收 3-5, 3-6)
        status="UNREACHABLE"

        send_discord "多機監控離線告警
        主機：${host}
        狀態：UNREACHABLE
        原因：SSH連線失敗或逾時"

        printf "%-22s %-13s %-6s %-6s %-8s %-6s\n" "$host" "$status" "-" "-" "-" "-"
        echo "[$timestamp] [$host] [$status] Connection failed or timed out" >> "$LOG_FILE"
        echo "${timestamp},${host},${status},,,," >> "$CSV_FILE"
    fi

done < "$HOSTS_FILE"
