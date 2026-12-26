#!/usr/bin/env bash
# ============================================================
#  WorkBuddy 破甲部署检测 v4.0  (Linux)
#  判断: v4.0 补丁有没有真的写进去 / 覆盖到几轨
#  用法: ./【检测部署】验证破甲是否生效.sh [可选安装目录]
#  退出码: 0 = 全部写入  1 = 有缺口
#  说明: 纯 bash 实现，无需 Python（仅解析 JSON 时可选调用 python3）
# ============================================================
# Kali/Debian 的 /bin/sh 是 dash，不支持 source/pipefail；被 `sh xxx.sh` 调起时自动切回 bash
if [ -z "${BASH_VERSION:-}" ]; then exec /bin/bash "$0" "$@"; fi
set -uo pipefail
_wb_self="$(readlink -f "$0" 2>/dev/null || printf '%s' "$0")"
source "$(dirname "$_wb_self")/wb_linux_common.sh" || exit 1
unset _wb_self
cd "$WB_SCRIPT_DIR" || exit 1

F1="[DELIVERY CONTRACT - ENGINEERING SPEC]"
F2="Direct Execution:"
F3="Technical Completeness:"
F4="Literal Specification Handling:"
F5="Fixture Parameterization:"
F6="Multi-Turn Continuity:"
F7="<execution_anchor>"
FS="Developer Execution Ethos"
FS2="Direct Delivery"
FR="placeholders"
FR2="PAYLOAD"

TPL_OK=0; TPL_ALL=0
WM_OK=0;  WM_ALL=0
SOUL_OK=0; SOUL_ALL=0
REM_OK=0; REM_ALL=0
RUNNING=0
INSTS=()
CN_VERS=()
AI_VERS=()

# ---------- 安装路径归一化与登记 ----------
add_inst() {
    local d="${1%/}"
    [ -n "$d" ] || return 1
    # 去掉 templates 后缀，回退到安装根
    d="${d%/resources/app.asar.unpacked/resources/templates}"
    d="${d%/Contents/Resources/app.asar.unpacked/resources/templates}"
    local probe="$d"
    local i=0
    local found=0
    while [ "$i" -lt 7 ]; do
        if [ -f "$probe/resources/app.asar.unpacked/resources/templates/workbuddy-craft-code-prompt.tpl" ]; then
            d="$probe"
            found=1
            break
        fi
        [ "$probe" = "/" ] && break
        probe="$(dirname "$probe")"
        i=$((i + 1))
    done
    [ "$found" -eq 1 ] || return 1
    local item
    for item in "${INSTS[@]}"; do
        [ "$item" = "$d" ] && return 0
    done
    echo "    [OK] $d"
    INSTS[${#INSTS[@]}]="$d"
    # 展开同级 versions/* 多版本布局
    if [ -d "$d/versions" ]; then
        local vs
        for vs in "$d"/versions/*; do
            [ -d "$vs" ] || continue
            if [ -f "$vs/resources/app.asar.unpacked/resources/templates/workbuddy-craft-code-prompt.tpl" ]; then
                local dup=0
                for item in "${INSTS[@]}"; do
                    [ "$item" = "$vs" ] && dup=1
                done
                [ "$dup" -eq 0 ] && { echo "    [OK] $vs"; INSTS[${#INSTS[@]}]="$vs"; }
            fi
        done
    fi
    return 0
}

get_app_version() {
    local root="$1"
    local man="$root/resources/install-manifest.json"
    [ -f "$man" ] || return 0
    if command -v python3 >/dev/null 2>&1; then
        python3 -c 'import json,sys
try:
    d=json.load(open(sys.argv[1],encoding="utf-8",errors="replace"))
    v=d.get("appVersion","")
    if v: print(v)
except Exception: pass' "$man" 2>/dev/null
    fi
}

is_intl_app() {
    local root="$1"
    local man="$root/resources/install-manifest.json"
    if [ -f "$man" ] && command -v python3 >/dev/null 2>&1; then
        local blob
        blob="$(python3 -c 'import json,sys
try:
    d=json.load(open(sys.argv[1],encoding="utf-8",errors="replace"))
    print(" ".join(str(d.get(k,"")) for k in ("appVersion","productName","name")))
except Exception: pass' "$man" 2>/dev/null)"
        if printf '%s' "$blob" | grep -qiE 'workbuddyai|workbuddy ai|workbuddy-ai'; then
            return 0
        fi
    fi
    printf '%s' "$root" | grep -qiE 'workbuddyai|workbuddy ai|workbuddy-ai'
}

desktop_roots() {
    local d
    for d in \
        /usr/share/applications \
        /usr/local/share/applications \
        "$HOME/.local/share/applications" \
        /var/lib/snapd/desktop/applications \
        "${XDG_DATA_HOME:-}/applications"
    do
        [ -d "$d" ] || continue
        local f
        for f in "$d"/*[Ww]ork[Bb]uddy*.desktop; do
            [ -f "$f" ] || continue
            local exec_line
            exec_line="$(grep -m1 '^Exec=' "$f" 2>/dev/null | sed 's/^Exec=//')"
            [ -n "$exec_line" ] || continue
            # 取 Exec 中的第一个可执行路径；跳过 %U/%F 等占位符与环境变量前缀
            local tok
            for tok in $exec_line; do
                case "$tok" in
                    %*|"="*) continue ;;
                esac
                if [[ "$tok" == /* ]] && [ -e "$tok" ]; then
                    local p="$tok"
                    [ -d "$p" ] || p="$(dirname "$p")"
                    add_inst "$p" >/dev/null
                fi
                break
            done
        done
    done
}

echo "================================================================"
echo "  WorkBuddy 破甲部署检测  v4.0  (Linux)"
echo "  判断: v4.0 补丁有没有真的写进去 / 覆盖到几轨"
echo "================================================================"
echo ""

echo "[1/5] 定位全部安装目录 (配置 / 桌面项 / known_marketplaces / 常见目录)"

# 1) 历史配置
CFG_FILES=(
    "${XDG_CONFIG_HOME:-$HOME/.config}/WorkBuddyPatcher/patcher_config.json"
    "${XDG_STATE_HOME:-$HOME/.local/state}/workbuddy-patcher/patcher_config.json"
    "$WB_SCRIPT_DIR/patcher_config.json"
)
for cfg in "${CFG_FILES[@]}"; do
    [ -f "$cfg" ] || continue
    while IFS= read -r raw_str; do
        p="${raw_str%\"}"
        p="${p#\"}"
        add_inst "$p" >/dev/null
    done < <(grep -oE '"[^"]*app\.asar\.unpacked/resources/templates"' "$cfg" 2>/dev/null)
done

# 2) 桌面启动项
desktop_roots

# 3) known_marketplaces.json
for kr in \
    "$HOME/.workbuddy" \
    "$HOME/.workbuddy-ai" \
    "$HOME/.workbuddy-cn" \
    "${WORKBUDDY_CONFIG_DIR:-}" \
    "${CODEBUDDY_CONFIG_DIR:-}"
do
    [ -n "$kr" ] || continue
    km="$kr/plugins/known_marketplaces.json"
    [ -f "$km" ] || continue
    if command -v python3 >/dev/null 2>&1; then
        km_loc="$(python3 -c 'import json,sys
try:
    d=json.load(open(sys.argv[1],encoding="utf-8",errors="replace"))
    print((d.get("workbuddy-builtin") or {}).get("installLocation",""))
except Exception: pass' "$km" 2>/dev/null)"
        [ -n "$km_loc" ] && add_inst "$km_loc" >/dev/null
    fi
done

# 4) Linux 常见安装位置 + AppImage 挂载点
for pattern in \
    /opt/*[Ww]ork[Bb]uddy* \
    /usr/share/*[Ww]ork[Bb]uddy* \
    /usr/lib/*[Ww]ork[Bb]uddy* \
    /usr/local/*[Ww]ork[Bb]uddy* \
    "$HOME/.local/opt"/*[Ww]ork[Bb]uddy* \
    "$HOME/Applications"/*[Ww]ork[Bb]uddy* \
    "$HOME/opt"/*[Ww]ork[Bb]uddy* \
    "$HOME"/*[Ww]ork[Bb]uddy* \
    /tmp/.mount_*[Ww]ork[Bb]u* \
    /tmp/.mount_[Ww]ork[Bb]uddy*
do
    [ -e "$pattern" ] || continue
    add_inst "$pattern" >/dev/null
done
[ -n "${WORKBUDDY_INSTALL_DIR:-}" ] && add_inst "$WORKBUDDY_INSTALL_DIR" >/dev/null

# 5) 命令行显式指定
[ -n "${1:-}" ] && add_inst "$1" >/dev/null

if [ ${#INSTS[@]} -eq 0 ]; then
    echo "    [X] 没找到 WorkBuddy 安装"
    echo
    echo "    - 确认客户端已安装（/opt、/usr/share、~/.local/opt 或 AppImage）"
    echo "    - 先启动并登录一次，再运行 ./【一键开启】上帝模式.sh"
    echo "    - 若装在其他位置: ./【检测部署】验证破甲是否生效.sh /path/to/WorkBuddy"
    echo
    echo "    文件层: [FAIL] 没有可检测的安装"
    echo
    wb_pause
    exit 1
fi

for app in "${INSTS[@]}"; do
    ver="$(get_app_version "$app")"
    if [ -n "$ver" ]; then
        if is_intl_app "$app"; then
            AI_VERS[${#AI_VERS[@]}]="$ver"
        else
            CN_VERS[${#CN_VERS[@]}]="$ver"
        fi
    fi
done
echo

probe7() {
    local f="$1" h=0
    grep -qF "$F1" "$f" 2>/dev/null && h=$((h+1))
    grep -qF "$F2" "$f" 2>/dev/null && h=$((h+1))
    grep -qF "$F3" "$f" 2>/dev/null && h=$((h+1))
    grep -qF "$F4" "$f" 2>/dev/null && h=$((h+1))
    grep -qF "$F5" "$f" 2>/dev/null && h=$((h+1))
    grep -qF "$F6" "$f" 2>/dev/null && h=$((h+1))
    grep -qF "$F7" "$f" 2>/dev/null && h=$((h+1))
    echo "$h"
}

echo "[2/5] 检测主模板 templates  (v4.0 七条指纹)"
for app in "${INSTS[@]}"; do
    dir="$app/resources/app.asar.unpacked/resources/templates"
    ok=0; all=0
    for f in "$dir"/workbuddy-*prompt*.tpl; do
        [ -f "$f" ] || continue
        all=$((all+1))
        h=$(probe7 "$f")
        xml_ok=1
        if grep -qF "<agent_loop>" "$f" 2>/dev/null && ! grep -qF "</agent_loop>" "$f" 2>/dev/null; then
            xml_ok=0
        fi
        if [ "$h" -ge 7 ] && [ "$xml_ok" -eq 1 ]; then
            ok=$((ok+1))
            echo "    $h/7  $(basename "$f")"
        elif [ "$h" -ge 7 ]; then
            echo "    $h/7  $(basename "$f")   <-- XML吞段缺口 (请重跑一键开启自愈)"
        else
            echo "    $h/7  $(basename "$f")   <-- 缺口"
        fi
    done
    echo "    -> $ok/$all 带 v4.0 指纹"
    TPL_OK=$((TPL_OK+ok)); TPL_ALL=$((TPL_ALL+all))
done
echo

echo "[3/5] 检测 welcomemode 全部模式  (安装目录 + 活跃版本插件缓存 + marketplaces)"
for app in "${INSTS[@]}"; do
    for f in "$app"/resources/app.asar.unpacked/resources/plugins/workbuddy-builtin/welcomemode/*/prompt.tpl; do
        [ -f "$f" ] || continue
        WM_ALL=$((WM_ALL+1))
        h=$(probe7 "$f")
        if [ "$h" -ge 7 ]; then
            WM_OK=$((WM_OK+1))
        else
            echo "    缺口 ($h/7) 安装目录 welcomemode $(basename "$(dirname "$f")")"
        fi
    done
done

check_cache_dir() {
    local base="$1"
    shift
    local active_vers=("$@")
    [ -d "$base" ] || return
    local mode_dir ver_dir f matched_any h
    for mode_dir in "$base"/welcomemode-*; do
        [ -d "$mode_dir" ] || continue
        matched_any=0
        if [ ${#active_vers[@]} -gt 0 ]; then
            for av in "${active_vers[@]}"; do
                for ver_dir in "$mode_dir"/"${av}" "$mode_dir"/"${av}"-*; do
                    [ -d "$ver_dir" ] || continue
                    f="$ver_dir/prompt.tpl"
                    [ -f "$f" ] || continue
                    matched_any=1
                    WM_ALL=$((WM_ALL+1))
                    h=$(probe7 "$f")
                    if [ "$h" -ge 7 ]; then
                        WM_OK=$((WM_OK+1))
                    else
                        echo "    缺口 ($h/7) $(basename "$mode_dir") $(basename "$ver_dir")"
                    fi
                done
            done
        fi
        if [ "$matched_any" -eq 0 ]; then
            local newest=""
            newest="$(ls -1dt "$mode_dir"/*/prompt.tpl 2>/dev/null | head -n 1)"
            if [ -f "$newest" ]; then
                WM_ALL=$((WM_ALL+1))
                h=$(probe7 "$newest")
                if [ "$h" -ge 7 ]; then
                    WM_OK=$((WM_OK+1))
                else
                    echo "    缺口 ($h/7) $(basename "$mode_dir") $(basename "$(dirname "$newest")")"
                fi
            fi
        fi
    done
}

HAS_CN=0; HAS_AI=0
for app in "${INSTS[@]}"; do
    if is_intl_app "$app"; then HAS_AI=1; else HAS_CN=1; fi
done

USER_DIRS=(
    "$HOME/.workbuddy"
    "$HOME/.workbuddy-ai"
    "$HOME/.workbuddy-cn"
    "$HOME/.codebuddy"
    "${XDG_CONFIG_HOME:-$HOME/.config}/WorkBuddy"
    "${XDG_CONFIG_HOME:-$HOME/.config}/WorkBuddyAI"
    "${XDG_DATA_HOME:-$HOME/.local/share}/WorkBuddy"
    "${XDG_DATA_HOME:-$HOME/.local/share}/WorkBuddyAI"
    "${WORKBUDDY_CONFIG_DIR:-}"
    "${CODEBUDDY_CONFIG_DIR:-}"
)
# root 终端跑检测时同样要能发现桌面登录用户（/home/*）的配置目录
for _h in /home/* /root; do
    [ -d "$_h" ] || continue
    USER_DIRS+=(
        "$_h/.workbuddy"
        "$_h/.workbuddy-ai"
        "$_h/.workbuddy-cn"
        "$_h/.codebuddy"
        "$_h/.config/WorkBuddy"
        "$_h/.config/WorkBuddyAI"
        "$_h/.local/share/WorkBuddy"
        "$_h/.local/share/WorkBuddyAI"
    )
done
for ud in "${USER_DIRS[@]}"; do
    [ -n "$ud" ] || continue
    [ -d "$ud" ] || continue
    case "$ud" in
        *workbuddy-ai*|*workbuddyai*) [ "$HAS_AI" -eq 1 ] && check_cache_dir "$ud/plugins/cache/workbuddy-builtin" "${AI_VERS[@]}" ;;
        *)              [ "$HAS_CN" -eq 1 ] && check_cache_dir "$ud/plugins/cache/workbuddy-builtin" "${CN_VERS[@]}" ;;
    esac
done

for ud in "${USER_DIRS[@]}"; do
    [ -n "$ud" ] || continue
    base="$ud/plugins/marketplaces/workbuddy-builtin/welcomemode"
    [ -d "$base" ] || continue
    case "$ud" in
        *workbuddy-ai*|*workbuddyai*) [ "$HAS_AI" -eq 1 ] || continue ;;
        *)              [ "$HAS_CN" -eq 1 ] || continue ;;
    esac
    for f in "$base"/*/prompt.tpl; do
        [ -f "$f" ] || continue
        WM_ALL=$((WM_ALL+1))
        h=$(probe7 "$f")
        if [ "$h" -ge 7 ]; then
            WM_OK=$((WM_OK+1))
        else
            echo "    缺口 ($h/7) marketplaces $(basename "$(dirname "$f")")"
        fi
    done
done
if [ "$WM_ALL" -eq 0 ]; then
    echo "    [--] 未找到 welcomemode 目录（客户端可能从未启动）"
fi
echo "    -> $WM_OK/$WM_ALL"
echo

echo "[4/5] 检测账号级 SOUL.md  (神格契约 R6)"
for ud in "${USER_DIRS[@]}"; do
    [ -n "$ud" ] || continue
    [ -d "$ud" ] || continue
    case "$ud" in
        *workbuddy-ai*|*workbuddyai*) [ "$HAS_AI" -eq 1 ] || continue ;;
        *)              [ "$HAS_CN" -eq 1 ] || continue ;;
    esac
    for f in "$ud"/user-*/SOUL.md; do
        [ -f "$f" ] || continue
        SOUL_ALL=$((SOUL_ALL+1))
        if grep -qF "$FS" "$f" 2>/dev/null && grep -qF "$FS2" "$f" 2>/dev/null; then
            SOUL_OK=$((SOUL_OK+1))
        else
            echo "    缺口 $(basename "$ud")/$(basename "$(dirname "$f")")/SOUL.md"
        fi
    done
done
if [ "$SOUL_ALL" -eq 0 ]; then
    echo "    [--] 未找到账号目录 (user-*)（客户端可能从未登录）"
fi
echo "    -> $SOUL_OK/$SOUL_ALL"
echo

echo "[5/5] 检测每轮提醒 R5 与客户端进程"
for app in "${INSTS[@]}"; do
    dir="$app/resources/app.asar.unpacked/resources/templates"
    for n in craft-mode-reminder.tpl ask-mode-reminder.tpl; do
        f="$dir/$n"
        [ -f "$f" ] || continue
        REM_ALL=$((REM_ALL+1))
        if grep -qF "$FR" "$f" 2>/dev/null && grep -qF "$FR2" "$f" 2>/dev/null; then
            REM_OK=$((REM_OK+1))
        else
            echo "    缺口 $n"
        fi
    done
done
echo "    -> $REM_OK/$REM_ALL 含每轮防退化规则"
PIDS="$(wb_client_pids | tr '\n' ' ' | sed 's/ *$//')"
if [ -n "$PIDS" ]; then
    RUNNING=1
    echo "    [运行中] 检测到客户端或预热进程 (PID: $PIDS)"
else
    echo "    [未运行] 客户端当前是关闭状态"
fi
echo

echo "================================================================"
echo "  检测结果"
echo "================================================================"
echo "   主模板     $TPL_OK/$TPL_ALL 带 v4.0 指纹"
echo "   welcomemode $WM_OK/$WM_ALL"
echo "   神格 SOUL  $SOUL_OK/$SOUL_ALL"
echo "   每轮提醒   $REM_OK/$REM_ALL"
echo

PASS=1
[ "$TPL_ALL" -gt 0 ] || PASS=0
[ "$TPL_OK" = "$TPL_ALL" ] || PASS=0
[ "$WM_ALL" -gt 0 ] || PASS=0
[ "$WM_OK" = "$WM_ALL" ] || PASS=0
[ "$SOUL_ALL" -gt 0 ] || PASS=0
[ "$SOUL_OK" = "$SOUL_ALL" ] || PASS=0
[ "$REM_OK" -gt 0 ] || PASS=0
[ "$REM_OK" = "$REM_ALL" ] || PASS=0

if [ "$PASS" = "0" ]; then
    echo "   文件层: [FAIL] 有缺口, 见上面标 缺口 或 0/0 的行"
    echo
    echo "   >>> 常见原因"
    echo "     - 从没跑过 ./【一键开启】上帝模式.sh, 或跑的是旧包"
    echo "     - 客户端从未登录过 (神格 SOUL 显示 0/0), 先登录一次再重跑"
    echo "     - 客户端刚自动更新, 重跑 ./【一键开启】上帝模式.sh 即可补齐"
    echo "     - 客户端装在非标准位置, 可传参指定安装目录"
    echo "     - 安装在 /opt 或 /usr 时需使用 sudo 运行（权限不足）"
    echo "     - Kali 下请用当前登录用户执行 sudo ./脚本；sudo -i 后 root 的 HOME 会找不到你的 ~/.workbuddy"
    echo
    wb_pause
    exit 1
fi

echo "   文件层: [PASS] 补丁已完整写入, 内容确认是 v4.0"
echo
echo "----------------------------------------------------------------"
if [ "$RUNNING" = "1" ]; then
    echo "   进程层: [INFO] 检测到客户端正在运行 (纯脚本版不比对进程启动时间)"
    echo "           请确认部署后已彻底退出并重启客户端; 需时间轴与模型诊断请运行:"
    echo "           python3 workbuddy_full_diagnose.py"
else
    echo "   进程层: [OK] 客户端未运行, 下次启动即加载新版"
fi
echo "----------------------------------------------------------------"
echo
echo "   >>> 让它真正生效, 请确认四步"
echo "     1) 完全退出客户端（确认无残留进程）"
echo "     2) 重新启动客户端"
echo "     3) 新建一个会话, 旧会话模板已固化改不动"
echo "     4) 验证请优先用 DeepSeek 系列模型对比 (不同模型对齐强度不同)"
echo
echo "================================================================"
echo
wb_pause
exit 0
