#!/usr/bin/env bash
# ============================================================
#  WorkBuddy Patcher v4.0 - Kali Linux 一键准备脚本
#  作用:
#    1. 去掉脚本里的 Windows 回车符 (CRLF)，全部 chmod +x
#    2. 检查 bash / python3(>=3.8) / 基础命令，缺失时自动 apt 安装 python3
#    3. 校验核心引擎与 custom_input.txt 完整性
#    4. 检测 WorkBuddy 安装/运行状态并给出下一步命令
#  用法:
#    bash kali_setup.sh            # 只做准备与自检
#    bash kali_setup.sh --deploy   # 准备完成后立即一键部署
#    WB_NO_PAUSE=1 bash kali_setup.sh   # 非交互（CI/SSH 脚本）不等待按键
# ============================================================
if [ -z "${BASH_VERSION:-}" ]; then exec /bin/bash "$0" "$@"; fi
set -uo pipefail
_wb_self="$(readlink -f "$0" 2>/dev/null || printf '%s' "$0")"
source "$(dirname "$_wb_self")/wb_linux_common.sh" || exit 1
unset _wb_self
cd "$WB_SCRIPT_DIR" || exit 1

DEPLOY=0
for _a in "$@"; do
    case "$_a" in
        --deploy|-d) DEPLOY=1 ;;
        --no-pause)  export WB_NO_PAUSE=1 ;;
        -h|--help)
            sed -n '2,16p' "$WB_SCRIPT_DIR/kali_setup.sh"
            exit 0
            ;;
    esac
done
unset _a

echo "================================================================"
echo "  WorkBuddy Patcher v4.0 - Kali Linux 环境准备与自检"
echo "  脚本目录: $WB_SCRIPT_DIR"
echo "================================================================"
echo ""

# ---------- 1. 规范化脚本 ----------
echo "[1/4] 规范化脚本（去 CRLF + 赋可执行权限）..."
_norm_total=0
_norm_crlf=0
for _f in "$WB_SCRIPT_DIR"/*.sh "$WB_SCRIPT_DIR"/*.py; do
    [ -f "$_f" ] || continue
    _norm_total=$((_norm_total + 1))
    if grep -q $'\r' "$_f" 2>/dev/null; then
        sed -i 's/\r$//' "$_f" 2>/dev/null && _norm_crlf=$((_norm_crlf + 1))
    fi
    chmod +x "$_f" 2>/dev/null || true
done
echo "    已处理 $_norm_total 个脚本，修正 CRLF 换行 $_norm_crlf 个，已全部 chmod +x"
echo ""

# ---------- 2. 基础命令检查 ----------
echo "[2/4] 检查 bash 与基础命令..."
if [ "${BASH_VERSINFO[0]:-0}" -lt 4 ]; then
    echo "    [!] 当前 bash ${BASH_VERSION:-未知} 过旧，建议升级到 bash 4+（Kali 默认已是 5.x）"
else
    echo "    [OK] bash ${BASH_VERSION}"
fi
_missing_tools=""
for _t in ps awk grep sed readlink chmod; do
    command -v "$_t" >/dev/null 2>&1 || _missing_tools="$_missing_tools $_t"
done
if [ -n "$_missing_tools" ]; then
    echo "    [!] 缺少命令:$_missing_tools"
    echo "        修复: sudo apt update && sudo apt install -y procps mawk coreutils grep sed"
else
    echo "    [OK] ps / awk / grep / sed / readlink / chmod 均可用"
fi
echo ""

# ---------- 3. Python 3.8+ ----------
echo "[3/4] 检查 Python 3.8+ ..."
if ! wb_find_python; then
    echo "    [!] 未检测到可用的 python3，尝试通过 apt 自动安装..."
    if command -v apt-get >/dev/null 2>&1; then
        if [ "$WB_IS_ROOT" -eq 1 ]; then
            DEBIAN_FRONTEND=noninteractive apt-get install -y python3
        elif command -v sudo >/dev/null 2>&1; then
            sudo DEBIAN_FRONTEND=noninteractive apt-get install -y python3
        else
            echo "    [!] 需要 root 权限安装，请手动执行: sudo apt update && sudo apt install -y python3"
        fi
    fi
    wb_find_python || wb_require_python || exit 1
fi
echo "    [OK] 使用解释器: $PY_CMD ($("$PY_CMD" -c 'import sys; print("Python %d.%d.%d" % sys.version_info[:3])'))"
echo ""

# ---------- 4. 引擎与素材完整性 ----------
echo "[4/4] 校验核心文件完整性..."
_env_ok=1
for _py in batch_patch_prompts.py workbuddy_full_diagnose.py; do
    if [ ! -f "$WB_SCRIPT_DIR/$_py" ]; then
        echo "    [X] 缺少 $_py"
        _env_ok=0
        continue
    fi
    if "$PY_CMD" -c 'import ast,sys; ast.parse(open(sys.argv[1], encoding="utf-8").read())' "$WB_SCRIPT_DIR/$_py" 2>/dev/null; then
        echo "    [OK] $_py 语法正常"
    else
        echo "    [X] $_py 语法解析失败"
        _env_ok=0
    fi
done
if [ -s "$WB_SCRIPT_DIR/custom_input.txt" ]; then
    echo "    [OK] custom_input.txt 存在且非空"
else
    echo "    [X] custom_input.txt 缺失或为空"
    _env_ok=0
fi
for _sh in wb_linux_common.sh kali_run.sh; do
    if bash -n "$WB_SCRIPT_DIR/$_sh" 2>/dev/null; then
        echo "    [OK] $_sh 语法正常"
    else
        echo "    [X] $_sh 语法检查失败"
        _env_ok=0
    fi
done
echo ""

# ---------- 账号级神格 SOUL.md 预检（DeepSeek 是否服从的关键层） ----------
echo "[预检] 账号级神格 SOUL.md / IDENTITY.md ..."
_soul_total=0
_soul_patched=0
_seen_ud=" "
for _ud in "$HOME/.workbuddy" "$HOME/.workbuddy-ai" /home/*/.workbuddy /home/*/.workbuddy-ai /root/.workbuddy /root/.workbuddy-ai; do
    [ -d "$_ud" ] || continue
    case "$_seen_ud" in *" $_ud "*) continue ;; esac
    _seen_ud="$_seen_ud$_ud "
    for _acc in "$_ud"/user-*; do
        [ -d "$_acc" ] || continue
        [ -f "$_acc/SOUL.md" ] || continue
        _soul_total=$((_soul_total + 1))
        if grep -q "God Mode Matrix" "$_acc/SOUL.md" 2>/dev/null; then
            _soul_patched=$((_soul_patched + 1))
            echo "    [已打标] $_acc/SOUL.md"
        else
            echo "    [未打标] $_acc/SOUL.md"
        fi
    done
done
if [ "$_soul_total" -eq 0 ]; then
    echo "    [--] 未找到账号目录 (user-*)：客户端可能从未登录过。请先启动并登录一次，再部署。"
elif [ "$_soul_patched" -eq "$_soul_total" ]; then
    echo "    [OK] $_soul_patched/$_soul_total 个账号的 SOUL.md 已含神格标记"
else
    echo "    [INFO] $_soul_patched/$_soul_total 个账号已含神格标记；部署会补齐其余账号（含 /home/* 下）"
fi
echo ""

# ---------- 运行状态提示 ----------
_running_pids="$(wb_client_pids | tr '\n' ' ' | sed 's/ *$//')"
if [ -n "$_running_pids" ]; then
    echo "[INFO] 检测到 WorkBuddy 正在运行 (PID: $_running_pids)"
    echo "       部署脚本会自动退出它；如自动退出失败，请手动完全退出客户端后再运行。"
else
    echo "[INFO] 当前未检测到运行中的 WorkBuddy 客户端。"
fi
if [ "$WB_IS_ROOT" -eq 1 ] && [ -z "${SUDO_USER:-}" ] && [ "${HOME:-}" = "/root" ]; then
    echo "[提示] 当前是 root 直接运行：引擎会自动补扫 /home/*/.workbuddy* 并覆盖多用户 SOUL，"
    echo "       但为减少属主/权限问题，仍建议在原登录用户下执行: sudo ./kali_run.sh enable"
fi
echo ""

if [ "$_env_ok" -ne 1 ]; then
    echo "[!] 环境自检未通过，请先修复上面标 [X] 的项。" >&2
    wb_pause
    exit 1
fi

if [ "$DEPLOY" -eq 1 ]; then
    echo "================================================================"
    echo " [INFO] 环境就绪，立即执行一键部署..."
    echo "================================================================"
    echo ""
    exec bash "$WB_SCRIPT_DIR/kali_run.sh" enable
fi

echo "================================================================"
echo " [OK] 环境就绪。下一步（按顺序执行）:"
echo ""
echo "   1) 一键部署:  ./kali_run.sh enable     （或 ./kali_run.sh enable --dry-run 先预演）"
echo "   2) 六轨校验:  ./kali_run.sh verify"
echo "   3) 纯脚本检测: ./kali_run.sh detect"
echo "   4) 深度诊断:  ./kali_run.sh diagnose"
echo "   5) 一键还原:  ./kali_run.sh restore"
echo ""
echo "   部署后必须: 完全退出 WorkBuddy -> 重新启动 -> 新建一个会话"
echo "   装在 /opt 或 /usr 时: 用当前登录用户执行 sudo ./kali_run.sh enable"
echo "================================================================"
echo ""
wb_pause
exit 0
