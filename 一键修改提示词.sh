#!/usr/bin/env bash
# ============================================================
#  WorkBuddy 进阶提示词定制工具 (Linux / v4.0 Clean Core)
#  用法: ./一键修改提示词.sh [任意 batch_patch_prompts.py 参数]
#        ./一键修改提示词.sh                # 进入交互式菜单
#        ./一键修改提示词.sh --auto         # 一键部署
#        ./一键修改提示词.sh --restore      # 一键还原
# ============================================================
# Kali/Debian 的 /bin/sh 是 dash，不支持 source/pipefail；被 `sh xxx.sh` 调起时自动切回 bash
if [ -z "${BASH_VERSION:-}" ]; then exec /bin/bash "$0" "$@"; fi
set -uo pipefail
_wb_self="$(readlink -f "$0" 2>/dev/null || printf '%s' "$0")"
source "$(dirname "$_wb_self")/wb_linux_common.sh" || exit 1
unset _wb_self
cd "$WB_SCRIPT_DIR" || exit 1

echo "================================================================"
echo "   WorkBuddy 进阶提示词定制工具 (Linux / v4.0)"
echo "   [v4.0 Clean Engineering Core + 尾部连续性锚点 - 自定义同步]"
echo "================================================================"
echo ""

wb_require_python || exit 1
echo "[OK] 启动 Python 执行环境: $PY_CMD"
echo ""

"$PY_CMD" "$WB_SCRIPT_DIR/batch_patch_prompts.py" "$@"
PY_RC=$?

if [ "$PY_RC" -ne 0 ]; then
    echo ""
    echo "[!] 提示: 脚本异常退出，退出代码 = $PY_RC"
    wb_pause
    exit "$PY_RC"
fi
exit 0
