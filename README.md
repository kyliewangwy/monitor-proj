# 多機遠端系統監控專題 (monitor-proj)

本專題使用 Bash 與 SSH 建立自動化多機遠端監控系統，定時收集各主機的**磁碟使用率、記憶體使用率、系統負載 (`load100`) 與指定程序 (`cron`) 運作狀態**，並整合 **Flask + Chart.js 網頁視覺化儀表板** 以及 **Discord Webhook / ntfy 自動告警通知**。

---

## 一、系統架構與檔案說明

```text
hosts.txt ──► monitor.sh (SSH 多機收集與門檻判斷)
                 ├──► monitor.log (文字執行紀錄)
                 ├──► monitor.csv (結構化歷史紀錄)
                 │       ├──► app.py (Flask + Chart.js 網頁視覺化儀表板)
                 │       └──► notify.sh (ntfy 狀態變化自動告警)
                 └──► Discord Webhook (異常 / 離線即時告警)
```

| 檔案 / 目錄 | 說明 |
| :--- | :--- |
| `monitor.sh` | 核心多機遠端監控腳本（讀取 `hosts.txt`、輸出總表、寫入 `monitor.log` 與 `monitor.csv`、發送 Discord 告警） |
| `hosts.txt` | 監控主機清單（格式：`帳號@IP`，一行一台，支援 `#` 註解） |
| `run_monitor.sh` | 整合執行腳本（依序執行 `monitor.sh` 與 `notify.sh`） |
| `notify.sh` | ntfy 狀態變化告警腳本（避免重複通知、支援失敗重試與匿名代號） |
| `discord.env.example` | Discord Webhook 設定範本（複製為 `discord.env` 後使用，不納入版控） |
| `notify.conf.example` | ntfy 告警設定範本（複製為 `notify.conf` 後使用，不納入版控） |
| `app.py` | Flask 網頁儀表板後端與 `/api/history` 歷史趨勢資料 API |
| `templates/`、`static/` | 網頁儀表板前端 HTML、CSS 與 Chart.js 折線圖腳本 |
| `requirements.txt` | Python 網頁儀表板相依套件清單 |
| `monitor.log`、`monitor.csv` | 實際執行產生的監控紀錄與 CSV 數據 |
| `crontab.txt` | Cron 自動排程設定輸出範例（`crontab -l`） |
| `README-dashboard.md` | 網頁視覺化儀表板詳細說明 |
| `README-notification.md` | ntfy 自動告警通知系統詳細說明 |

---

## 二、如何執行（從頭架設步驟）

### 1. 安裝系統必要套件
在主控端（執行監控的機器）安裝 SSH、套件工具與 Python 虛擬環境支援；被監控端需安裝並啟動 `openssh-server`：

```bash
sudo apt update
sudo apt install -y openssh-server openssh-client curl jq python3-venv
sudo systemctl enable --now ssh
```

### 2. 設定 SSH 免密碼金鑰登入
於主控端產生金鑰，並將公鑰部署至所有要監控的主機（包含本機或同網段虛擬機）：

```bash
# 產生金鑰（若已有 ~/.ssh/id_ed25519 可略過）
ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519 -N ""

# 將公鑰複製到目標主機（請替換為實際的 帳號@IP）
ssh-copy-id 帳號@IP

# 手動測試連線一次，確認首次指紋信任登記完成且無須輸入密碼
ssh 帳號@IP "echo OK"
```

### 3. 編輯主機清單 (`hosts.txt`)
打開 `hosts.txt`，填入欲監控的主機（一行一台，`#` 開頭為註解）：

```text
hanson@10.0.2.15
hanson@10.0.2.3
hanson@10.0.2.4
```

### 4. 賦予腳本執行權限並手動測試監控
```bash
cd ~/monitor-proj
chmod +x monitor.sh notify.sh run_monitor.sh
./monitor.sh
```
執行後終端機會印出各主機狀態總表（`OK`、`WARNING` 或 `UNREACHABLE`），並自動產生 / 附加寫入 `monitor.log` 與 `monitor.csv`。
- 門檻參數可於 `monitor.sh` 開頭調整：預設 `DISK_TH=80` (%)、`MEM_TH=80` (%)、`LOAD100_TH=150`、`TARGET_PROC="cron"`。

---

## 三、設定自動告警通知（選用）

> 若未設定通知或保留預設範本字樣，`monitor.sh` 與 `run_monitor.sh` 仍會正常完成監控，不會中斷流程。

### 方式 A：Discord Webhook 告警
```bash
cp discord.env.example discord.env
chmod 600 discord.env
nano discord.env
```
將 `DISCORD_WEBHOOK` 替換為自己的 Discord 頻道 Webhook 網址即可。

### 方式 B：ntfy 狀態變化告警
```bash
cp notify.conf.example notify.conf
chmod 600 notify.conf
nano notify.conf
```
將 `NOTIFY_ENABLED=true` 開啟並填入 `NTFY_URL="https://ntfy.sh/你的頻道名稱"`，接著執行 `./run_monitor.sh`（詳見 `README-notification.md`）。

---

## 四、設定 Cron 自動排程

執行 `crontab -e` 加入每 5 分鐘定時監控（請確認路徑與實際專案位置一致）：

```cron
# 基本多機監控排程
*/5 * * * * /home/hanson/monitor-proj/monitor.sh >> /home/hanson/monitor-proj/cron.log 2>&1
```
*(若啟用 ntfy 狀態通知，亦可改用 `flock` 呼叫 `run_monitor.sh`，詳見 `README-notification.md` 第六節。)*

設定完成後可透過以下指令確認排程：
```bash
crontab -l
```

---

## 五、啟動網頁視覺化監控儀表板

```bash
cd ~/monitor-proj
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
python app.py
```
啟動後於瀏覽器開啟：`http://127.0.0.1:5000`（即使尚未產生 `monitor.csv` 亦可安全開啟頁面，待監控資料寫入後每 30 秒自動更新，詳見 `README-dashboard.md`）。

---

## 六、安全性設計與使用的開源專案

- **安全性設計**：
  - SSH 採用 `-n -o BatchMode=yes -o ConnectTimeout=5`，離線主機不卡死排程、不阻塞後續主機檢查。
  - 私鑰與敏感通知網址（`discord.env`、`notify.conf`）皆列入 `.gitignore`，僅提供 `.example` 設定範本。
  - 打包繳交前已確認專案目錄內不含任何 SSH 私鑰（`id_ed25519`）或個人 API Token。
- **使用的開源專案**：
  - [Flask](https://github.com/pallets/flask)：Web 伺服器與歷史資料 API
  - [Chart.js](https://github.com/chartjs/Chart.js)：前端資源趨勢折線圖視覺化
  - [ntfy](https://github.com/binwiederhier/ntfy)：HTTP 推播告警通知服務
