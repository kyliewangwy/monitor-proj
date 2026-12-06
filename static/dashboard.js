// === 1. 取得網頁元素 ===
const hostSelect = document.getElementById("hostSelect");
const canvas = document.getElementById("historyChart");

let chart = null;

// 將空白資料轉換為 null，避免離線主機被誤判為 0
function toNumber(value) {
    return value === "" || value == null
        ? null : Number(value);
}

// === 2. 取得指定主機的歷史資料 ===
async function loadHistory() {

    const host = hostSelect.value;

    const response = await fetch(
        "/api/history?host=" + encodeURIComponent(host),
        { cache: "no-store" }
    );

    const data = await response.json();

    // === 3. 整理監控數據 ===
    const times = data.map(row => row.timestamp);
    const disks = data.map(row => toNumber(row.disk));
    const mems = data.map(row => toNumber(row.mem));

    // 將 load100 還原成原始系統負載
    const loads = data.map(row => {
        const value = toNumber(row.load100);
        return value === null ? null : value / 100;
    });

    // 清除舊圖表
    if (chart !== null) {
        chart.destroy();
    }

    // === 4. 建立歷史監控折線圖 ===
    chart = new Chart(canvas, {
        type: "line",

        data: {
            labels: times,

            datasets: [
                {
                    label: "磁碟使用率 (%)",
                    data: disks,
                    borderColor: "#60a5fa",
                    yAxisID: "y",
                    tension: 0.2
                },
                {
                    label: "記憶體使用率 (%)",
                    data: mems,
                    borderColor: "#4ade80",
                    yAxisID: "y",
                    tension: 0.2
                },
                {
                    label: "系統負載",
                    data: loads,
                    borderColor: "#fbbf24",
                    yAxisID: "load",
                    tension: 0.2
                }
            ]
        },

        options: {
            responsive: true,
            color: "#f1f5f9",

            scales: {
                // 左側座標軸：資源使用率
                y: {
                    min: 0,
                    max: 100,
                    position: "left",
                    ticks: {
                        color: "#cbd5e1"
                    }
                },

                // 右側座標軸：系統負載
                load: {
                    min: 0,
                    position: "right",
                    ticks: {
                        color: "#fbbf24"
                    },
                    grid: {
                        drawOnChartArea: false
                    }
                },

                // X 軸：監控時間
                x: {
                    ticks: {
                        color: "#cbd5e1"
                    }
                }
            }
        }
    });
}

// === 5. 記住使用者選擇的主機 ===
const savedHost = sessionStorage.getItem("selectedHost");

if (savedHost !== null) {
    const exists = Array.from(hostSelect.options)
        .some(option => option.value === savedHost);

    if (exists) {
        hostSelect.value = savedHost;
    }
}

// 切換主機時儲存選擇並更新圖表
hostSelect.addEventListener("change", () => {
    sessionStorage.setItem("selectedHost", hostSelect.value);
    loadHistory();
});

// 網頁開啟時載入歷史圖表
if (hostSelect.options.length > 0) {
    loadHistory();
}

// === 6. 每 30 秒自動重新載入網頁 ===
setInterval(() => {
    window.location.reload();
}, 30000);
