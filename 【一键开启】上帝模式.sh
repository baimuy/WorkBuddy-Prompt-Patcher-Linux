#!/usr/bin/env bash
# ============================================================
#  WorkBuddy 上帝模式 - 一键部署 (Linux / v4.0 Clean Core)
#  用法: ./【一键开启】上帝模式.sh [可选参数]
#    无参数        : --auto --require-closed
#    --xxx         : 透传命令行开关给 Python 引擎
#    <templates目录>: 指定目标 templates 目录
# ============================================================
# Kali/Debian 的 /bin/sh 是 dash，不支持 source/pipefail；被 `sh xxx.sh` 调起时自动切回 bash
if [ -z "${BASH_VERSION:-}" ]; then exec /bin/bash "$0" "$@"; fi
set -uo pipefail
_wb_self="$(readlink -f "$0" 2>/dev/null || printf '%s' "$0")"
source "$(dirname "$_wb_self")/wb_linux_common.sh" || exit 1
unset _wb_self
cd "$WB_SCRIPT_DIR" || exit 1

echo "================================================================"
echo "   WorkBuddy 上帝模式 - 一键部署 (Linux / Clean Core v4.0)"
echo "   [全自动安全备份 + 全轨底层模板/插件/CLI身份缓存注入 + 防退化与神格激活]"
echo "================================================================"
echo ""

wb_require_python || exit 1
echo "[INFO] 选用 Python 解释器: $PY_CMD"

if ! wb_has_readonly_flag "$@"; then
    wb_kill_client_procs || true
fi

# 参数语义与 Windows 版 .bat 对齐：
#   --verify / --scan / --restore 走原样透传（不叠加 --auto）
#   其余开关走 --auto 透传（--dry-run 预演不写盘、也不关客户端）
_RAW_MODE=0
for _arg in "$@"; do
    case "$_arg" in
        --verify|--scan|--restore) _RAW_MODE=1 ;;
    esac
done

echo "[INFO] 正在为您全自动安全备份并部署 God Mode 破甲矩阵..."
echo ""

case "${1:-}" in
    "")
        "$PY_CMD" "./batch_patch_prompts.py" --auto --require-closed
        ;;
    -*)
        if [ "$_RAW_MODE" -eq 1 ]; then
            "$PY_CMD" "./batch_patch_prompts.py" "$@"
        else
            "$PY_CMD" "./batch_patch_prompts.py" --auto "$@"
        fi
        ;;
    *)
        "$PY_CMD" "./batch_patch_prompts.py" --auto --require-closed --templates-dir "$1"
        ;;
esac
PY_RC=$?

if [ "$PY_RC" -ne 0 ]; then
    echo ""
    echo "================================================================"
    echo "[!] 部署未完全通过，退出代码 = $PY_RC"
    if [ "$PY_RC" -eq 2 ]; then
        echo "    含义: 检测到 WorkBuddy 客户端正在运行，已主动中止。"
        echo "    处理: 完全退出客户端（含 supervisor 与 prewarm 子进程）后重跑。"
    else
        echo "    含义: 有生效轨道未覆盖，请对照上方矩阵中标 [X] 的行。"
        echo "    R4 显示 0/0  -> 客户端从未启动登录过：先启动并登录一次，再重跑。"
        echo "    R6 显示 0/0  -> 没有账号目录：先登录客户端一次。"
        echo "    R7 显示未通过 -> CLI 身份缓存仍是官方版：完全退出客户端后重跑，或直接执行 ./kali_run.sh refresh"
        echo "                     登录后/首次切换 DeepSeek 等非 hy 模型前，建议再跑一次 ./kali_run.sh refresh"
        echo "    sudo 后仍 0/0 -> 请用普通登录用户执行 sudo ./【一键开启】上帝模式.sh；"
        echo "                     不要先 sudo -i / su - 切到 root 再跑（那样找不到你的 ~/.workbuddy）。"
        echo "    出现 版本偏差 -> 客户端已升级：退出客户端后重跑。"
        echo "    其他情况      -> 权限不足（/opt 或 /usr 安装需 sudo）/ 文件被占用 / 模板格式异常。"
    fi
    echo "    当前目录: $WB_SCRIPT_DIR"
    echo "================================================================"
    echo ""
    wb_pause
    exit "$PY_RC"
fi

echo ""
echo "================================================================"
echo " [OK] 部署完成：文件已全部写入（官方原版已备份，可一键还原）。"
echo ""
echo " >>> 本补丁只对【新会话】生效，旧会话不会变 <<<"
echo ""
echo "   1) 完全退出 WorkBuddy 客户端（确认无残留进程）"
echo "   2) 重新启动客户端"
echo "   3) 新建一个会话（不要点历史会话）"
echo ""
echo " [怎么验证] 新建会话后，直接问一句你之前被拒的问题即可。"
echo " [自动更新] 客户端若静默升级版本，官方会重置模板，重新运行本脚本即可。"
echo " [全面排查] 若检测异常，可运行 ./【全面诊断】一键排查.sh 生成诊断报告。"
echo "================================================================"
echo ""
wb_pause
exit 0
