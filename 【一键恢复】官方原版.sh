#!/usr/bin/env bash
# ============================================================
#  WorkBuddy 官方原版 - 一键还原 (Linux / v4.0 Restore Official)
#  用法: ./【一键恢复】官方原版.sh [可选参数]
# ============================================================
# Kali/Debian 的 /bin/sh 是 dash，不支持 source/pipefail；被 `sh xxx.sh` 调起时自动切回 bash
if [ -z "${BASH_VERSION:-}" ]; then exec /bin/bash "$0" "$@"; fi
set -uo pipefail
_wb_self="$(readlink -f "$0" 2>/dev/null || printf '%s' "$0")"
source "$(dirname "$_wb_self")/wb_linux_common.sh" || exit 1
unset _wb_self
cd "$WB_SCRIPT_DIR" || exit 1

echo "================================================================"
echo "   WorkBuddy 官方原版 - 一键还原 (Linux / v4.0 Restore to Official)"
echo "   [从本地备份全量还原: 系统模板 + 根代理 + 用户神格 + 会话缓存]"
echo "================================================================"
echo ""

wb_require_python || exit 1
echo "[INFO] 选用 Python 解释器: $PY_CMD"

if ! wb_has_readonly_flag "$@"; then
    wb_kill_client_procs || true
fi

echo "[INFO] 正在从本地安全备份一键还原官方原始出厂状态..."
echo ""

case "${1:-}" in
    "")
        "$PY_CMD" "./batch_patch_prompts.py" --restore --require-closed
        ;;
    -*)
        "$PY_CMD" "./batch_patch_prompts.py" --restore --require-closed "$@"
        ;;
    *)
        "$PY_CMD" "./batch_patch_prompts.py" --restore --require-closed --templates-dir "$1"
        ;;
esac
PY_RC=$?

if [ "$PY_RC" -ne 0 ]; then
    echo ""
    echo "================================================================"
    echo "[!] 还原过程中出现异常，退出代码 = $PY_RC"
    if [ "$PY_RC" -eq 2 ]; then
        echo "    含义: 检测到 WorkBuddy 客户端仍在运行，已主动中止还原。"
        echo "    处理: 完全退出客户端（含 supervisor 与 prewarm）后重跑。"
    else
        echo "    常见原因: 权限不足（/opt 或 /usr 安装需 sudo）/ 未找到出厂备份 / 文件被占用"
    fi
    echo "================================================================"
    echo ""
    wb_pause
    exit "$PY_RC"
fi

echo ""
echo "================================================================"
echo " [OK] 一键还原全量成功！"
echo " [OK] 系统模板、根代理、神格与会话缓存均已核验 0 残留！"
echo " [提示] 现在可以重新打开 WorkBuddy 客户端使用官方原版。"
echo "================================================================"
echo ""
wb_pause
exit 0
