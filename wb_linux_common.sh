#!/usr/bin/env bash
# ============================================================
#  WorkBuddy Patcher v4.0 - Linux 公共函数库
#  由同目录下所有 .sh 入口脚本 source 引入，勿单独执行。
# ============================================================

WB_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
export PYTHONIOENCODING="utf-8"
export PYTHONUTF8="1"

# ---------- Python 3.8+ 解释器探测 ----------
wb_find_python() {
    PY_CMD=""
    local cand
    for cand in \
        "$WB_SCRIPT_DIR/.venv/bin/python3" \
        "$WB_SCRIPT_DIR/.venv/bin/python" \
        "$WB_SCRIPT_DIR/venv/bin/python3" \
        "$WB_SCRIPT_DIR/venv/bin/python" \
        "$HOME/.local/share/WorkBuddyPatcher/python-embed/bin/python3" \
        "/opt/homebrew/bin/python3" \
        "/usr/local/bin/python3" \
        "/usr/bin/python3"
    do
        wb_try_python "$cand" && return 0
    done
    for cand in $(command -v python3 2>/dev/null) $(command -v python 2>/dev/null); do
        wb_try_python "$cand" && return 0
    done
    return 1
}

wb_try_python() {
    local exe="$1"
    [ -n "$exe" ] || return 1
    [ -x "$exe" ] || return 1
    "$exe" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 8) else 1)' >/dev/null 2>&1 || return 1
    PY_CMD="$exe"
    return 0
}

wb_require_python() {
    if wb_find_python; then
        return 0
    fi
    echo "[!] 错误: 未检测到可用的 Python 3.8+ 环境！" >&2
    echo "    Ubuntu/Debian : sudo apt install python3" >&2
    echo "    RHEL/CentOS   : sudo dnf install python3" >&2
    echo "    Arch          : sudo pacman -S python" >&2
    echo "    Alpine        : apk add python3" >&2
    echo "    安装后请确保 python3 位于 PATH 中，再重新运行本脚本。" >&2
    wb_pause
    return 1
}

# ---------- 交互式暂停（非 TTY 环境自动跳过） ----------
wb_pause() {
    if [ -t 0 ]; then
        read -r -n 1 -s -p "按任意键退出..." _ || true
        echo ""
    fi
}

# ---------- 进程祖先链（防止杀掉自己或外层 shell） ----------
wb_excluded_pids() {
    local cur="$$" out="" i=0
    while [ -n "$cur" ] && [ "$cur" != "0" ] && [ "$i" -lt 24 ]; do
        case " $out " in *" $cur "*) break ;; esac
        out="$out $cur"
        cur="$(ps -o ppid= -p "$cur" 2>/dev/null | tr -d '[:space:]')"
        i=$((i + 1))
    done
    printf '%s' "$out"
}

# ---------- 列出 WorkBuddy 客户端 / supervisor / 预热进程 PID ----------
# 只匹配真实客户端可执行文件或其 node harness，避免把补丁目录路径误判为客户端。
wb_client_pids() {
    local excl
    excl="$(wb_excluded_pids)"
    ps -eo pid=,args= 2>/dev/null | awk -v excl="$excl" '
        BEGIN { n = split(excl, a, " "); for (i = 1; i <= n; i++) skip[a[i]] = 1 }
        {
            pid = $1
            if (pid in skip) next
            line = tolower($0)
            # 排除本补丁工具自身与诊断/启动脚本
            if (line ~ /workbuddy-patcher|batch_patch_prompts|workbuddy_full_diagnose|wb_linux_common|一键|【/) next
            # 真实 WorkBuddy 客户端特征（单行正则以兼容 mawk/busybox awk）
            hit = (line ~ /appimage|\.appdir|\.app\/contents|workbuddy-editor-sdk-supervisor|\/opt\/workbuddy|\/usr\/(local\/)?(share|lib)\/workbuddy|workbuddy\.exe|workbuddy-app|workbuddyai|workbuddy ai|\.workbuddy(-ai)?\/binaries\/node\/|@genie\/agent-harness|--agent-harness-private/)
            if (line ~ /workbuddy/ && hit) print pid
        }
    '
}

wb_is_client_running() {
    [ -n "$(wb_client_pids)" ]
}

# ---------- 安全关闭客户端进程以释放模板文件锁 ----------
wb_kill_client_procs() {
    wb_is_client_running || return 0
    echo "[INFO] 检测到 WorkBuddy 客户端或预热进程正在运行，正在自动退出以释放文件锁..."
    local pids i
    # 先结束 supervisor，防止其重新拉起 node 预热子进程
    pids="$(wb_client_pids | while read -r p; do
        ps -o args= -p "$p" 2>/dev/null | grep -qi 'supervisor' && echo "$p"
    done)"
    [ -n "$pids" ] && kill $pids >/dev/null 2>&1 || true

    for i in 1 2 3 4 5; do
        wb_is_client_running || return 0
        sleep 1
    done
    pids="$(wb_client_pids)"
    [ -n "$pids" ] && kill $pids >/dev/null 2>&1 || true
    for i in 1 2 3; do
        wb_is_client_running || return 0
        sleep 1
    done
    pids="$(wb_client_pids)"
    if [ -n "$pids" ]; then
        echo "[INFO] 常规退出未完全结束，正在强制结束残留进程..."
        for p in $pids; do
            ps -o args= -p "$p" 2>/dev/null | grep -qi 'supervisor' && kill -9 "$p" >/dev/null 2>&1 || true
        done
        kill -9 $pids >/dev/null 2>&1 || true
        sleep 1
    fi
    if wb_is_client_running; then
        echo "[!] 警告: 仍有客户端进程无法关闭（可能需要 sudo 或手动退出）。" >&2
        return 1
    fi
    return 0
}

# ---------- 是否包含只读/探测类参数（此类模式无需关闭客户端） ----------
wb_has_readonly_flag() {
    local a
    for a in "$@"; do
        case "$a" in
            --dry-run|--verify|--scan|-h|--help) return 0 ;;
        esac
    done
    return 1
}
