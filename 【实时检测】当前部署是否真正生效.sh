#!/usr/bin/env bash
# ============================================================
#  WorkBuddy 实时生效检测 (Linux / v4.0)
#  六轨文件层 + 进程加载层 + 会话时间戳层
#  用法: ./【实时检测】当前部署是否真正生效.sh
# ============================================================
# Kali/Debian 的 /bin/sh 是 dash，不支持 source/pipefail；被 `sh xxx.sh` 调起时自动切回 bash
if [ -z "${BASH_VERSION:-}" ]; then exec /bin/bash "$0" "$@"; fi
set -uo pipefail
_wb_self="$(readlink -f "$0" 2>/dev/null || printf '%s' "$0")"
source "$(dirname "$_wb_self")/wb_linux_common.sh" || exit 1
unset _wb_self
cd "$WB_SCRIPT_DIR" || exit 1

echo "================================================================"
echo "   WorkBuddy 实时生效检测 v4.0 (Linux / 六轨 + 进程层 + 会话层)"
echo "   说明: 专门测试当前部署的文件是否已写入并真正被客户端加载"
echo "================================================================"
echo ""

wb_require_python || exit 1
echo "[INFO] 选用 Python 解释器: $PY_CMD"
echo "[INFO] 正在执行六轨文件校验与进程/会话时间戳比对..."
echo ""

"$PY_CMD" "$WB_SCRIPT_DIR/batch_patch_prompts.py" --verify --verbose "$@"
PY_RC=$?

echo ""
echo "================================================================"
if [ "$PY_RC" -eq 0 ]; then
    echo " [OK] 文件层六轨全绿!"
    echo "      请重点确认上方 [A 进程层] 与 [B 会话层] 是否均为 [就绪]:"
    echo "        - 若 A 层提示进程启动早于写入: 请彻底退出 WorkBuddy 后重开"
    echo "        - 若 B 层提示会话早于写入: 请在客户端内新建一个会话"
else
    echo " [!] 检测未完全通过 (退出码 = $PY_RC)"
    echo "     请对照上方矩阵中标记缺失的轨道:"
    echo "       - 没跑过部署或客户端刚自动更新: 请重新运行 ./【一键开启】上帝模式.sh"
    echo "       - R4/R6 显示 0/0: 请先正常打开并登录一次 WorkBuddy 客户端"
fi
echo "================================================================"
echo ""
wb_pause
exit "$PY_RC"
