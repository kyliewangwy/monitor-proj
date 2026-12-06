from flask import Flask, render_template, request, jsonify
from pathlib import Path
import csv

# 建立 Flask 網頁應用程式
app = Flask(__name__)

# === 1. 設定監控資料檔案路徑 ===
BASE_DIR = Path(__file__).resolve().parent
CSV_FILE = BASE_DIR / "monitor.csv"


# === 2. 讀取各主機的最新監控資料 ===
@app.route("/")
def home():

    latest = {}

    # 讀取 CSV 並保留各主機最後寫入的紀錄
    with open(CSV_FILE, "r", encoding="utf-8") as file:
        reader = csv.DictReader(file)

        for row in reader:
            latest[row["host"]] = row

    hosts = list(latest.values())

    # === 3. 統計各類主機數量 ===
    total = len(hosts)
    ok = 0
    warning = 0
    unreachable = 0

    for host in hosts:
        if host["status"] == "OK":
            ok += 1
        elif host["status"] == "WARNING":
            warning += 1
        elif host["status"] == "UNREACHABLE":
            unreachable += 1

    # === 4. 取得最後監控時間 ===
    last_update = "尚無資料"

    for host in hosts:
        if last_update == "尚無資料":
            last_update = host["timestamp"]
        elif host["timestamp"] > last_update:
            last_update = host["timestamp"]

    # === 5. 將資料與統計結果傳送至 HTML ===
    return render_template(
        "index.html",
        hosts=hosts,
        total=total,
        ok=ok,
        warning=warning,
        unreachable=unreachable,
        last_update=last_update
    )

# === 歷史監控資料 API ===
@app.route("/api/history")
def history():

    # 取得使用者選擇的主機名稱
    host = request.args.get("host")

    # 儲存指定主機的歷史紀錄
    records = []

    with open(CSV_FILE, "r", encoding="utf-8") as file:
        reader = csv.DictReader(file)

        for row in reader:

            # 只保留指定主機的資料
            if row["host"] == host:
                records.append(row)

    # 回傳最近 30 筆監控紀錄
    return jsonify(records[-30:])
# === 6. 啟動 Flask 網頁伺服器 ===
if __name__ == "__main__":
    app.run()
