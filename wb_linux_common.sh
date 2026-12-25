#!/usr/bin/env bash
# ============================================================
#  WorkBuddy Patcher v4.0 - Linux / Kali 公共函数库
#  由同目录下所有 .sh / kali_run.sh 入口脚本 source 引入，勿单独执行。
#
#  Kali 适配要点：
#   1. PATH / UTF-8 locale 归一化（精简容器、sudo、cron 下也能正常工作）
#   2. sudo 运行时把 HOME 还原为真实用户主目录，避免去 /root/.workbuddy 空找
#   3. 退出时把 root 代写的状态目录归属还给真实用户
#   4. 进程识别覆盖 /opt、/usr、~/.local/opt、~/Applications、AppImage 挂载点
# ============================================================

# ---------- 基础环境归一化 ----------
case ":$PATH:" in
    *":/usr/local/sbin:"*|*":/usr/sbin:"*) ;;
    *) export PATH="$PATH:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" ;;
esac

if [ -z "${LC_ALL:-}" ]; then
    _wb_charmap="$(locale charmap 2>/dev/null || true)"
    case "$_wb_charmap" in
        UTF-8|utf-8) ;;
        *)
            if command -v locale >/dev/null 2>&1 && locale -a 2>/dev/null | grep -qiE '^C\.utf-?8$'; then
                export LC_ALL="C.UTF-8"
                export LANG="C.UTF-8"
            fi
            ;;
    esac
    unset _wb_charmap
fi

# ---------- 本库所在目录（解析符号链接，任意 cwd / 软链调用均准确） ----------
_wb_src="${BASH_SOURCE[0]:-$0}"
if command -v readlink >/dev/null 2>&1; then
    _wb_src="$(readlink -f "$_wb_src" 2>/dev/null || printf '%s' "$_wb_src")"
fi
WB_SCRIPT_DIR="$(cd "$(dirname "$_wb_src")" && pwd -P)"
unset _wb_src

export PYTHONIOENCODING="utf-8"
export PYTHONUTF8="1"
export PYTHONDONTWRITEBYTECODE="1"

WB_IS_ROOT=0
[ "$(id -u 2>/dev/null || echo 1)" -eq 0 ] && WB_IS_ROOT=1

# ---------- sudo 场景：还原真实用户 HOME ----------
# Kali 下部署到 /opt、/usr 需要 sudo；而 sudo 默认把 HOME 重置为 /root，
# 引擎会去 /root/.workbuddy 找账号目录，导致 R4/R6 全部 0/0、校验永远失败。
wb_fix_sudo_home() {
    [ "$WB_IS_ROOT" -eq 1 ] || return 0
    local real_user="${SUDO_USER:-}"
    [ -n "$real_user" ] && [ "$real_user" != "root" ] || return 0
    local real_home=""
    if command -v getent >/dev/null 2>&1; then
        real_home="$(getent passwd "$real_user" 2>/dev/null | cut -d: -f6)"
    fi
    if [ -z "$real_home" ] && [ -r /etc/passwd ]; then
        real_home="$(awk -F: -v u="$real_user" '$1 == u { print $6; exit }' /etc/passwd 2>/dev/null)"
    fi
    [ -n "$real_home" ] && [ -d "$real_home" ] || return 0
    if [ "${HOME:-}" != "$real_home" ]; then
        echo "[INFO] 检测到 sudo 运行：HOME 由 ${HOME:-<空>} 还原为真实用户主目录 $real_home" >&2
        export HOME="$real_home"
        export USER="$real_user"
        export LOGNAME="$real_user"
    fi
    return 0
}
wb_fix_sudo_home

# 退出时把 root 在真实用户 HOME 下新建的状态/配置目录归还给该用户
wb_fix_owner_on_exit() {
    local rc=$?
    if [ "$WB_IS_ROOT" -eq 1 ] && [ -n "${SUDO_USER:-}" ] && [ "${SUDO_USER}" != "root" ] \
        && command -v chown >/dev/null 2>&1 && [ -n "${HOME:-}" ] && [ -d "$HOME" ]; then
        local d
        for d in "$HOME/.local/state/workbuddy-patcher" "$HOME/.config/WorkBuddyPatcher"; do
            [ -d "$d" ] && chown -R "$SUDO_USER" "$d" 2>/dev/null || true
        done
    fi
    return "$rc"
}
trap wb_fix_owner_on_exit EXIT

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
    echo "    Kali / Debian : sudo apt update && sudo apt install -y python3" >&2
    echo "    Ubuntu        : sudo apt install python3" >&2
    echo "    RHEL/CentOS   : sudo dnf install python3" >&2
    echo "    Arch          : sudo pacman -S python" >&2
    echo "    Alpine        : apk add python3" >&2
    echo "    安装后请确保 python3 位于 PATH 中，再重新运行本脚本。" >&2
    wb_pause
    return 1
}

# ---------- 交互式暂停（非 TTY 或 WB_NO_PAUSE=1 时自动跳过） ----------
wb_pause() {
    [ "${WB_NO_PAUSE:-0}" = "1" ] && return 0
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
            if (line ~ /workbuddy-patcher|batch_patch_prompts|workbuddy_full_diagnose|wb_linux_common|kali_setup|kali_run|一键|【/) next
            # 真实 WorkBuddy 客户端特征（单行正则以兼容 mawk/busybox awk）
            hit = (line ~ /appimage|\.appdir|\.app\/contents|workbuddy-editor-sdk-supervisor|\/opt\/workbuddy|\/usr\/(local\/)?(share|lib)\/workbuddy|workbuddy\.exe|workbuddy-app|workbuddyai|workbuddy ai|\.workbuddy(-ai)?\/binaries\/node\/|@genie\/agent-harness|--agent-harness-private|\.local\/opt\/workbuddy|\/applications\/workbuddy|\.mount_[^ ]*workbu|codebuddy/)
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

# ---------- 以 root 身份运行时，当前用户是否有权写目标目录 ----------
# 仅用于自检脚本给出可执行提示，不改变主流程。
wb_dir_writable() {
    local d="${1:-}"
    [ -n "$d" ] && [ -d "$d" ] || return 1
    if [ -w "$d" ]; then
        return 0
    fi
    # 普通用户对 /opt、/usr 下的目录可能 -w 为假；root 或 sudo 下再实测一次
    if [ "$WB_IS_ROOT" -eq 1 ]; then
        [ -w "$d" ]
    else
        return 1
    fi
}
