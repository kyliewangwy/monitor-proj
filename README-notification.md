:::writing{variant="document" id="81642"}
# ntfy 自動告警通知系統

## 一、功能介紹

本功能使用 Bash 與開源通知服務 ntfy，整合原有的多主機監控系統，在主機狀態改變時自動發送通知。

### 主要功能

- 主機異常警告通知。
- 主機無法連線通知。
- 主機恢復正常通知。
- 防止相同狀態重複通知。
- 通知失敗後重新嘗試。
- 匿名主機代號，避免公開主機帳號及 IP。
- 過濾已移除的監控主機。
- 使用 flock 防止重複執行。
- 支援 Cron 自動排程。

## 二、系統需求

- Linux
- Bash 4.0 以上
- curl
- awk
- flock
- Cron
- 可連線至 ntfy.sh 的網路環境

## 三、檔案說明

| 檔案 | 用途 |
|---|---|
| notify.sh | 狀態判斷及通知傳送 |
| notify.conf.example | 通知設定範本 |
| notify.conf | 本機私人設定 |
| notify_state.tsv | 儲存上一次確認的主機狀態 |
| notify_alias.tsv | 儲存匿名主機代號 |
| run_monitor.sh | 整合監控及通知程式 |
| cron_monitor.log | 排程執行紀錄 |

## 四、設定方式

複製設定檔：

```
cp notify.conf.example notify.conf
chmod 600 notify.conf
nano notify.conf
```

修改設定內容：

```
NOTIFY_ENABLED=true
NTFY_URL="https://ntfy.sh/YOUR_TOPIC"
NOTIFY_TIMEOUT=10
```

請將 YOUR_TOPIC 替換為自行建立且難以猜測的通知頻道名稱，並透過 ntfy 網頁或應用程式訂閱該頻道。

## 五、執行方式

手動執行：

```
bash monitor.sh
bash notify.sh
```

或者使用整合腳本：

```
bash run_monitor.sh
```

## 六、Cron 自動排程

執行：

```
crontab -e
```

若專案位於家目錄下的 monitor-proj 資料夾，可新增以下排程：

```
*/5 * * * * /usr/bin/flock -n "$HOME/monitor-proj/run_monitor.lock" /bin/bash "$HOME/monitor-proj/run_monitor.sh" >> "$HOME/monitor-proj/cron_monitor.log" 2>&1
```

系統將每五分鐘自動執行監控與通知。

若已有監控排程，應調整原有排程，避免重複執行。

## 七、通知類型

| 狀態變化 | 通知 |
|---|---|
| OK → WARNING | Monitor Warning |
| OK → UNREACHABLE | Monitor Offline |
| WARNING → OK | Monitor Recovered |
| UNREACHABLE → OK | Monitor Recovered |
| 狀態未改變 | 不發送通知 |

## 八、安全性設計

- 私人通知設定不提交至 GitHub。
- 使用匿名主機代號發送通知。
- 本機私人設定及狀態檔案限制存取權限。
- 使用 HTTPS 傳送通知。
- 不傳送主機帳號、IP、密碼及 SSH 金鑰。
- 通知功能預設關閉。

## 九、目前限制

- 使用 ntfy.sh 公共服務，未設定存取控制的通知頻道不具備真正的私密性。
- 通知功能依賴網路及外部服務。
- 通知失敗後，若異常狀態持續存在，將於下次執行時重新嘗試。
- 尚未建立完整的待發送事件佇列，因此可能遺漏短暫異常事件。

## 十、使用的開源專案

ntfy

- 官方網站：https://ntfy.sh/
- GitHub：https://github.com/binwiederhier/ntfy

本功能透過 HTTP API 串接 ntfy 通知服務。
:::
