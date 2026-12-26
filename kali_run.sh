#!/usr/bin/env bash
# ============================================================
#  WorkBuddy Patcher v4.0 - Kali 统一入口（纯 ASCII 文件名）
#  用法:
#    ./kali_run.sh enable   [参数...]   一键部署（等同 ./【一键开启】上帝模式.sh）
#    ./kali_run.sh restore  [参数...]   一键还原（等同 ./【一键恢复】官方原版.sh）
#    ./kali_run.sh verify               六轨校验 + 进程/会话层（等同 ./【实时检测】...）
#    ./kali_run.sh refresh              仅刷新 CLI 身份缓存并复核（登录后/切模型前随时可跑）
#    ./kali_run.sh detect               纯 bash 六轨检测，不需要 Python
#    ./kali_run.sh diagnose [参数...]   全量深度诊断，生成 workbuddy_diagnose_report.txt
#    ./kali_run.sh selftest             离线自测（临时目录模拟缓存刷新/校验/还原，不动真实客户端）
#    ./kali_run.sh menu                 交互式菜单（等同 ./一键修改提示词.sh 无参数）
#
#  说明:
#   - 被 `sh kali_run.sh ...` 调起会自动切回 bash（Kali 的 /bin/sh 是 dash）
#   - 中文文件名若在传输中丢失/乱码，enable/restore/verify 仍会直接调用 Python 引擎
#   - WB_NO_PAUSE=1 可跳过结尾的“按任意键”
# ============================================================
if [ -z "${BASH_VERSION:-}" ]; then exec /bin/bash "$0" "$@"; fi
set -uo pipefail
_wb_self="$(readlink -f "$0" 2>/dev/null || printf '%s' "$0")"
source "$(dirname "$_wb_self")/wb_linux_common.sh" || exit 1
unset _wb_self
cd "$WB_SCRIPT_DIR" || exit 1

usage() {
    sed -n '2,18p' "$WB_SCRIPT_DIR/kali_run.sh"
}

# 在脚本目录里按候选名找中文入口脚本（找不到返回非 0）
wb_find_entry() {
    local n
    for n in "$@"; do
        if [ -f "$WB_SCRIPT_DIR/$n" ]; then
            printf '%s' "$WB_SCRIPT_DIR/$n"
            return 0
        fi
    done
    return 1
}

ACTION="${1:-}"
if [ $# -gt 0 ]; then shift; fi

case "$ACTION" in
    enable)
        wb_require_python || exit 1
        _entry="$(wb_find_entry '【一键开启】上帝模式.sh' 2>/dev/null || true)"
        if [ -n "$_entry" ]; then
            exec bash "$_entry" "$@"
        fi
        echo "[INFO] 未找到中文入口脚本，直接调用 Python 引擎部署..."
        if ! wb_has_readonly_flag "$@"; then
            wb_kill_client_procs || true
        fi
        # 首个位置参数若不是开关，按 --templates-dir 处理
        if [ $# -gt 0 ] && [ "${1#-}" = "$1" ]; then
            set -- --templates-dir "$@"
        fi
        exec "$PY_CMD" "$WB_SCRIPT_DIR/batch_patch_prompts.py" --auto --require-closed "$@"
        ;;
    restore)
        wb_require_python || exit 1
        _entry="$(wb_find_entry '【一键恢复】官方原版.sh' 2>/dev/null || true)"
        if [ -n "$_entry" ]; then
            exec bash "$_entry" "$@"
        fi
        echo "[INFO] 未找到中文入口脚本，直接调用 Python 引擎还原..."
        if ! wb_has_readonly_flag "$@"; then
            wb_kill_client_procs || true
        fi
        if [ $# -gt 0 ] && [ "${1#-}" = "$1" ]; then
            set -- --templates-dir "$@"
        fi
        exec "$PY_CMD" "$WB_SCRIPT_DIR/batch_patch_prompts.py" --restore --require-closed "$@"
        ;;
    verify|realtime)
        wb_require_python || exit 1
        echo "[INFO] 使用 $PY_CMD 执行六轨文件校验 + 进程/会话层检测..."
        exec "$PY_CMD" "$WB_SCRIPT_DIR/batch_patch_prompts.py" --verify --verbose "$@"
        ;;
    detect)
        _entry="$(wb_find_entry '【检测部署】验证破甲是否生效.sh' 2>/dev/null || true)"
        if [ -n "$_entry" ]; then
            exec bash "$_entry" "$@"
        fi
        echo "[INFO] 未找到中文检测脚本，改用 Python 引擎校验..."
        wb_require_python || exit 1
        exec "$PY_CMD" "$WB_SCRIPT_DIR/batch_patch_prompts.py" --verify --verbose "$@"
        ;;
    diagnose)
        wb_require_python || exit 1
        exec "$PY_CMD" "$WB_SCRIPT_DIR/workbuddy_full_diagnose.py" "$@"
        ;;
    refresh|refresh-cache)
        wb_require_python || exit 1
        echo "[INFO] 仅刷新 CLI harness 身份缓存 (agent-cli-prompt-vars) 并复核..."
        exec "$PY_CMD" "$WB_SCRIPT_DIR/batch_patch_prompts.py" --refresh-cache "$@"
        ;;
    selftest)
        wb_require_python || exit 1
        exec "$PY_CMD" "$WB_SCRIPT_DIR/batch_patch_prompts.py" --selftest "$@"
        ;;
    menu)
        wb_require_python || exit 1
        if [ ! -t 0 ]; then
            echo "[!] 当前不是交互式终端，menu 需要 TTY；自动化请用 enable / restore / verify / diagnose。" >&2
            exit 2
        fi
        _entry="$(wb_find_entry '一键修改提示词.sh' 2>/dev/null || true)"
        if [ -n "$_entry" ]; then
            exec bash "$_entry" "$@"
        fi
        exec "$PY_CMD" "$WB_SCRIPT_DIR/batch_patch_prompts.py" "$@"
        ;;
    ""|-h|--help|help)
        usage
        exit 0
        ;;
    *)
        echo "[!] 未知动作: $ACTION" >&2
        echo "" >&2
        usage >&2
        exit 2
        ;;
esac
