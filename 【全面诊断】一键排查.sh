#!/usr/bin/env bash
# ============================================================
#  WorkBuddy 全面深度诊断 (Linux / v4.0)
#  用法: ./【全面诊断】一键排查.sh [可选参数]
#  报告输出: workbuddy_diagnose_report.txt (同目录)
# ============================================================
# Kali/Debian 的 /bin/sh 是 dash，不支持 source/pipefail；被 `sh xxx.sh` 调起时自动切回 bash
if [ -z "${BASH_VERSION:-}" ]; then exec /bin/bash "$0" "$@"; fi
set -uo pipefail
_wb_self="$(readlink -f "$0" 2>/dev/null || printf '%s' "$0")"
source "$(dirname "$_wb_self")/wb_linux_common.sh" || exit 1
unset _wb_self
cd "$WB_SCRIPT_DIR" || exit 1

echo "========================================================================="
echo "  WorkBuddy 全面深度诊断工具 v4.0 (Linux)"
echo "  一次性排查: 多份安装冲突 / 桌面项错位 / 六轨+marketplaces /"
echo "             进程与 prewarm 残留 / 新旧会话时间戳 / 使用的模型"
echo "  提示: 若装在极偏僻目录，可直接把路径作为第一个参数传入"
echo "========================================================================="
echo ""

wb_require_python || exit 1

if [ ! -f "$WB_SCRIPT_DIR/workbuddy_full_diagnose.py" ]; then
    echo "[!] 错误: 同目录下缺少 workbuddy_full_diagnose.py！" >&2
    wb_pause
    exit 1
fi

echo "[INFO] Python 解释器: $PY_CMD"
echo "[INFO] 正在扫描并生成诊断报告，请稍候 3~5 秒..."
echo ""

"$PY_CMD" "$WB_SCRIPT_DIR/workbuddy_full_diagnose.py" "$@"
DIAG_RC=$?

echo ""
echo "[提示] 完整诊断文本已保存在同目录: workbuddy_diagnose_report.txt"
echo ""
wb_pause
exit "$DIAG_RC"
