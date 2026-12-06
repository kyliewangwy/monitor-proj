# 多機遠端監控系統 - 網頁儀表板

## 功能介紹

- 動態顯示各主機最新監控狀態
- 正常、異常、離線主機數量統計
- 磁碟及記憶體使用率進度條
- 歷史監控趨勢圖
- 動態選擇監控主機
- 每 30 秒自動更新網頁

## 使用的開源專案

- Flask：網頁伺服器與資料 API
  https://github.com/pallets/flask
- Chart.js：歷史資料視覺化
  https://github.com/chartjs/Chart.js

## 安裝方式

```bash
sudo apt install python3-venv
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

## 執行方式

設定 hosts.txt 與 SSH 金鑰登入後，
先執行監控腳本產生 CSV 資料。

```bash
bash monitor.sh
python app.py
```

使用瀏覽器開啟：

http://127.0.0.1:5000

## 系統架構

monitor.sh → monitor.csv → Flask → Chart.js

網頁每 30 秒重新讀取監控資料。
資料收集頻率則由 Cron 排程決定。

## 測試結果

已完成單機 SSH 真實監控資料整合測試。
多機整合由小組共同驗證。
