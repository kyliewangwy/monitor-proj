#!/usr/bin/env bash
set -euo pipefail

# === 1. 設定檔案路徑與權限 ===
BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

CSV_FILE="${BASE_DIR}/monitor.csv"
STATE_FILE="${BASE_DIR}/notify_state.tsv"
ALIAS_FILE="${BASE_DIR}/notify_alias.tsv"
CONFIG_FILE="${BASE_DIR}/notify.conf"
LOCK_FILE="${BASE_DIR}/notify.lock"
HOSTS_FILE="${BASE_DIR}/hosts.txt"

# 限制新建立檔案的存取權限
umask 077

# === 2. 載入通知設定 ===
# 未設定通知功能時，直接正常結束
if [ ! -f "$CONFIG_FILE" ]; then
    echo "尚未設定通知功能"
    exit 0
fi

source "$CONFIG_FILE"

# 檢查通知功能是否啟用
if [[ "${NOTIFY_ENABLED:-false}" != "true" ]]; then
    echo "通知功能已關閉"
    exit 0
fi

# 確認使用官方 HTTPS 通知服務
if [[ ! "${NTFY_URL:-}" =~ ^https://ntfy\.sh/[a-zA-Z0-9_-]+$ ]] ||
   [[ "$NTFY_URL" == "https://ntfy.sh/YOUR_TOPIC" ]]; then
    echo "錯誤：通知網址設定不正確"
    exit 1
fi

# === 3. 防止通知程式同時執行 ===
exec 9>"$LOCK_FILE"

if ! flock -n 9; then
    echo "通知程式正在執行"
    exit 0
fi

# === 4. 檢查監控資料 ===
if [ ! -f "$CSV_FILE" ]; then
    echo "錯誤：找不到監控資料"
    exit 1
fi

# === 5. 建立狀態陣列 ===
declare -A previous
declare -A current
# 目前需要監控的主機清單
declare -A active_hosts

# 檢查主機清單是否存在
if [ ! -f "$HOSTS_FILE" ]; then
    echo "錯誤：找不到主機清單"
    exit 1
fi

# 讀取主機清單，忽略空白行與註解
while read -r host || [[ -n "$host" ]]; do
    [[ -z "$host" || "$host" == \#* ]] && continue

    active_hosts["$host"]=1
done < "$HOSTS_FILE"

# 讀取上一次成功處理的狀態
if [ -f "$STATE_FILE" ]; then
    while read -r host status; do
        [[ -z "$host" ]] && continue
        previous["$host"]="$status"
    done < "$STATE_FILE"
fi

# 取得每台主機的最新監控狀態
while read -r host status; do
    [[ -z "$host" ]] && continue
    current["$host"]="$status"

done < <(
    awk -F ',' '
        NR > 1 && NF == 7 && $2 != "" &&
        ($3 == "OK" || $3 == "WARNING" ||
         $3 == "UNREACHABLE") {
            latest[$2] = $3
        }

        END {
            for (host in latest) {
                print host, latest[host]
            }
        }
    ' "$CSV_FILE"
)

# === 6. 匿名主機代號管理 ===
get_alias() {

    local host="$1"
    local alias=""
    local next_id

    touch "$ALIAS_FILE"

    # 尋找已存在的匿名代號
    alias=$(awk -F '\t' -v h="$host" '
        $1 == h {
            print $2
            exit
        }
    ' "$ALIAS_FILE")

    if [[ -n "$alias" ]]; then
        echo "$alias"
        return
    fi

    # 自動分配新的匿名代號
    next_id=$(awk -F '\t' '
        {
            n = substr($2, 6) + 0
            if (n > max) max = n
        }
        END {
            print max + 1
        }
    ' "$ALIAS_FILE")

    alias=$(printf "Node-%03d" "$next_id")

    printf "%s\t%s\n" "$host" "$alias" >> "$ALIAS_FILE"

    echo "$alias"
}

# === 7. ntfy 通知函式 ===
send_notification() {

    local title="$1"
    local message="$2"
    local priority="$3"

    # 使用 HTTPS 發送匿名通知
    curl -fsS \
        --max-time "${NOTIFY_TIMEOUT:-10}" \
        -H "Title: $title" \
        -H "Priority: $priority" \
        -d "$message" \
        "$NTFY_URL" > /dev/null 2>&1
}

# === 8. 比較新舊狀態 ===
for host in "${!current[@]}"; do

    # 跳過已經不在監控清單中的主機
    if [[ "${active_hosts[$host]:-0}" != "1" ]]; then
        continue
    fi
    old_status="${previous[$host]:-UNKNOWN}"
    new_status="${current[$host]}"

    alias=$(get_alias "$host")

    # 狀態未改變，不重複發送
    if [[ "$old_status" == "$new_status" ]]; then
        echo "[$alias] 狀態未改變：$new_status"
        continue
    fi

    # 第一次檢查且狀態正常，不發送通知
    if [[ "$old_status" == "UNKNOWN" &&
          "$new_status" == "OK" ]]; then

        previous["$host"]="$new_status"
        echo "[$alias] 初始化正常狀態"
        continue
    fi

    # 根據最新狀態設定通知內容
    case "$new_status" in

        WARNING)
            title="Monitor Warning"
            priority=4
            ;;

        UNREACHABLE)
            title="Monitor Offline"
            priority=5
            ;;

        OK)
            title="Monitor Recovered"
            priority=3
            ;;
    esac

    # 發送匿名通知，不包含真實帳號或 IP
    message="$alias: $old_status -> $new_status"

    if send_notification "$title" "$message" "$priority"; then

        echo "[$alias] 通知成功：$message"

        # 只有通知成功後才更新狀態
        previous["$host"]="$new_status"

    else

        # 保留舊狀態，下一次執行時重新嘗試
        echo "[$alias] 通知失敗，下次重新嘗試"

    fi

done

# === 9. 儲存成功處理的主機狀態 ===
# 先寫入暫存檔，再取代原本狀態檔
# 移除已不需要監控的主機狀態
for host in "${!previous[@]}"; do
    if [[ "${active_hosts[$host]:-0}" != "1" ]]; then
        unset 'previous[$host]'
    fi
done

TEMP_FILE=$(mktemp "${STATE_FILE}.XXXXXX")

trap 'rm -f "$TEMP_FILE"' EXIT

for host in "${!previous[@]}"; do
    printf "%s\t%s\n" \
        "$host" "${previous[$host]}" >> "$TEMP_FILE"
done

mv "$TEMP_FILE" "$STATE_FILE"
