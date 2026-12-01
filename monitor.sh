#!/usr/bin/env bash
set -euo pipefail

TARGET_PROC="cron"

disk=$(df / | tail -1 | awk '{print $5}' | tr -d '%')
mem=$(free | awk 'NR==2{printf "%.0f", $3*100/$2}')
load100=$(awk '{printf "%.0f", $1*100}' /proc/loadavg)

if pgrep -x "$TARGET_PROC" > /dev/null; then
    proc_running=1
else
    proc_running=0
fi

echo "disk=${disk} mem=${mem} load100=${load100} proc_running=${proc_running}"
