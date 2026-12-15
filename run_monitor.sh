#!/usr/bin/env bash
set -euo pipefail

# 取得腳本所在目錄
BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 執行主機監控
bash "${BASE_DIR}/monitor.sh"

# 執行異常通知
bash "${BASE_DIR}/notify.sh"
