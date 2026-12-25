#!/usr/bin/env bash
# 将当前 Linux 版补丁包推送到自己的 GitHub 仓库
# 用法：
#   export GITHUB_TOKEN="<你的 Personal Access Token>"   # 不要写进脚本
#   ./push_to_github.sh                    # 默认仓库名 WorkBuddy-Prompt-Patcher-Linux
#   REPO_NAME=my-repo ./push_to_github.sh  # 自定义仓库名
set -euo pipefail

REPO_NAME="${REPO_NAME:-WorkBuddy-Prompt-Patcher-Linux}"
REPO_DESC="${REPO_DESC:-Linux port of WorkBuddy-Prompt-Patcher (local system prompt customization with one-click restore)}"

if [ -z "${GITHUB_TOKEN:-}" ]; then
    echo "缺少 GITHUB_TOKEN。请先生成 Personal Access Token 并导出："
    echo "  export GITHUB_TOKEN=\"<你的 Personal Access Token>\""
    echo "  GitHub -> Settings -> Developer settings -> Personal access tokens -> Tokens (classic)"
    echo "  勾选 repo 权限（或细粒度 token 勾选 Contents: Read/Write + Metadata: Read）"
    exit 1
fi

API="https://api.github.com"
AUTH_HEADER="Authorization: Bearer ${GITHUB_TOKEN}"

# 1. 获取当前登录用户
USER_JSON="$(curl -fsS -H "$AUTH_HEADER" "${API}/user")"
GH_USER="$(printf '%s' "$USER_JSON" | sed -n 's/.*"login": *"\([^"]*\)".*/\1/p' | head -n 1)"
if [ -z "$GH_USER" ]; then
    echo "无法解析 GitHub 用户名，请检查 token 是否有效。" >&2
    exit 1
fi
echo "当前 GitHub 账户: ${GH_USER}"

# 2. 创建仓库（若已存在则跳过）
CREATE_PAYLOAD="$(printf '{"name":"%s","description":"%s","private":false,"auto_init":false}' "$REPO_NAME" "$REPO_DESC")"
CREATE_CODE="$(curl -sS -o /tmp/wb_repo_create.json -w '%{http_code}' \
    -X POST -H "$AUTH_HEADER" -H 'Accept: application/vnd.github+json' \
    -H 'Content-Type: application/json' -d "$CREATE_PAYLOAD" "${API}/user/repos")"
if [ "$CREATE_CODE" = "201" ]; then
    echo "已创建仓库: ${GH_USER}/${REPO_NAME}"
elif [ "$CREATE_CODE" = "422" ]; then
    echo "仓库已存在，将直接推送: ${GH_USER}/${REPO_NAME}"
else
    echo "创建仓库失败 (HTTP ${CREATE_CODE}):" >&2
    cat /tmp/wb_repo_create.json >&2
    exit 1
fi

# 2b. 设置 GitHub topics，便于按 Linux / WorkBuddy / 上帝模式等关键词搜索到
TOPICS_PAYLOAD='{"names":["linux","workbuddy","workbuddy-god-mode","workbuddy-prompt-patcher","prompt-patcher","god-mode","system-prompt","bash","ubuntu","debian","appimage","soul-md"]}'
TOPICS_CODE="$(curl -sS -o /dev/null -w '%{http_code}' \
    -X PUT -H "$AUTH_HEADER" -H 'Accept: application/vnd.github+json' \
    -H 'Content-Type: application/json' -d "$TOPICS_PAYLOAD" \
    "${API}/repos/${GH_USER}/${REPO_NAME}/topics")"
echo "GitHub topics 设置: HTTP ${TOPICS_CODE}"

# 3. 初始化本地 git 仓库并提交（不写入 token 到 .git/config）
cd "$(dirname "$0")"
if [ ! -d .git ]; then
    git init -b main
fi
git config user.name "${GH_USER}"
git config user.email "${GIT_AUTHOR_EMAIL:-${GH_USER}@users.noreply.github.com}"
git add -A
if git diff --cached --quiet; then
    echo "没有待提交的变更。"
else
    git commit -m "Linux port of WorkBuddy-Prompt-Patcher with restore and attribution docs"
fi

# 4. 通过临时 HTTP Authorization Header 推送，避免凭据落盘
REMOTE="https://github.com/${GH_USER}/${REPO_NAME}.git"
if ! git remote get-url origin >/dev/null 2>&1; then
    git remote add origin "$REMOTE"
else
    git remote set-url origin "$REMOTE"
fi

B64="$(printf 'x-access-token:%s' "$GITHUB_TOKEN" | base64 | tr -d '\n')"
git -c "http.extraheader=Authorization: Basic ${B64}" push -u origin HEAD:main

echo "推送完成: https://github.com/${GH_USER}/${REPO_NAME}"
