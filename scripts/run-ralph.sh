#!/usr/bin/env bash
# scripts/run-ralph.sh — 启动 codex-ralph 自主 PRD 实现循环
#
# 用法（在你的项目目录下运行）：
#   cd ~/github/your-project
#   ~/github/harness-codex/scripts/run-ralph.sh --prd-file PRD.md
#   ~/github/harness-codex/scripts/run-ralph.sh --prd-file PRD.md --verify "pytest tests/"
#   ~/github/harness-codex/scripts/run-ralph.sh --prd "构建一个 TODO API"
#
# 参数（透传给 ralph.sh）：
#   --prd-file FILE       PRD 文件路径（推荐）
#   --prd TEXT            内联 PRD 描述
#   --verify CMD          验证命令（可重复，每个 story 完成后执行）
#   --max-iterations N    最大迭代次数（默认 200）
#   --max-attempts N      单 story 最大重试次数（默认 5）
#   --no-commit           不自动 git commit
#   --branch NAME         在指定分支上工作
#   --dry-run             预览不执行

set -euo pipefail

# ── 激活 nvm ──────────────────────────────────────────────────
export NVM_DIR="$HOME/.nvm"
# shellcheck source=/dev/null
source "$NVM_DIR/nvm.sh"

# ── 关键 BUG FIX: 显式导出 CODEX_BIN ─────────────────────────
# ralph.sh 调用 gen-prd.sh 时是子 shell，不继承局部变量。
# gen-prd.sh 默认路径是 macOS 的 /Applications/Codex.app/...
# 这里显式导出，确保 gen-prd.sh 能找到正确的 codex binary。
CODEX_PATH="$(which codex 2>/dev/null || true)"
if [ -z "$CODEX_PATH" ]; then
    echo "❌ codex 不在 PATH 中"
    echo "   请先执行：source ~/.nvm/nvm.sh"
    exit 1
fi
export CODEX_BIN="$CODEX_PATH"
echo "→ CODEX_BIN: $CODEX_BIN"

# ── 检查 codex-ralph 已安装 ───────────────────────────────────
RALPH_SCRIPT="$HOME/.codex/skills/codex-ralph/scripts/ralph.sh"
if [ ! -f "$RALPH_SCRIPT" ]; then
    echo "❌ codex-ralph 未安装，请先运行 setup.sh"
    exit 1
fi

# ── 检查 jq ───────────────────────────────────────────────────
if ! command -v jq &>/dev/null; then
    echo "❌ jq 未安装：sudo apt install jq"
    exit 1
fi

# ── 检查必须在 git 仓库中 ─────────────────────────────────────
if ! git rev-parse --git-dir &>/dev/null; then
    echo "⚠️  当前目录不是 git 仓库（ralph 需要 git commit 保存进度）"
    read -r -p "   自动初始化 git 仓库？[y/N] " confirm
    if [[ "$confirm" =~ ^[Yy]$ ]]; then
        git init
        git add -A
        git commit -m "chore: init repo for codex-ralph" 2>/dev/null || \
            git commit --allow-empty -m "chore: init empty repo for codex-ralph"
        echo "✓ git 仓库已初始化"
    else
        exit 1
    fi
fi

# ── 显示已有进度 ──────────────────────────────────────────────
PROGRESS_FILE=".codex/ralph/prd.json"
if [ -f "$PROGRESS_FILE" ]; then
    echo ""
    echo "📊 检测到已有进度，将从上次中断处继续："
    total=$(jq '.userStories | length' "$PROGRESS_FILE")
    done_count=$(jq '[.userStories[] | select(.passes == true)] | length' "$PROGRESS_FILE")
    pending=$(jq '[.userStories[] | select(.passes == false)] | length' "$PROGRESS_FILE")
    echo "   总计: $total  |  ✅ 已完成: $done_count  |  ⏳ 待执行: $pending"
    echo ""
fi

echo ""
echo "╔═════════════════════════════════════════════╗"
echo "║  codex-ralph 自主执行循环                   ║"
echo "║  项目：$(pwd | xargs basename)              "
echo "║  后端：$(grep 'base_url' ~/.codex/config.toml 2>/dev/null | awk '{print $3}' | tr -d '"' || echo 'default')"
echo "╚═════════════════════════════════════════════╝"
echo ""
echo "ℹ  中断后重新运行同样的命令即可从上次继续"
echo "ℹ  监控：scripts/monitor.sh ralph"
echo ""

# 透传所有参数给 ralph.sh
# 注意：不需要手动传 --model，ralph.sh 会从 CODEX_BIN 的 config.toml 读取
exec bash "$RALPH_SCRIPT" "$@"
