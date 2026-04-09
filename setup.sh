#!/usr/bin/env bash
# harness-codex/setup.sh — 安装所有自主编码工具
set -euo pipefail

# ── 0. 激活 nvm ────────────────────────────────────────────────
export NVM_DIR="$HOME/.nvm"
# shellcheck source=/dev/null
source "$NVM_DIR/nvm.sh"

echo ""
echo "╔══════════════════════════════════════════════════╗"
echo "║        harness-codex 安装脚本                    ║"
echo "╚══════════════════════════════════════════════════╝"
echo ""

# ── 验证前置条件 ───────────────────────────────────────────────
if ! command -v codex &>/dev/null; then
    echo "❌ codex 未找到。请先安装：npm install -g @openai/codex"
    exit 1
fi
echo "✓ codex: $(codex --version 2>/dev/null || echo '已安装')"

if ! command -v node &>/dev/null; then
    echo "❌ Node.js 未找到（需要通过 nvm 激活）"
    exit 1
fi
echo "✓ node: $(node --version)"

# ── 1. 安装 oh-my-codex（omx CLI）────────────────────────────
echo ""
echo "▶ [1/3] 安装 oh-my-codex..."
if command -v omx &>/dev/null; then
    echo "  已安装，跳过（版本：$(omx --version 2>/dev/null || echo 'unknown')）"
else
    npm install -g oh-my-codex
    echo "  ✓ oh-my-codex 安装完成"
fi

# ── 2. 安装 codex-ralph skill ─────────────────────────────────
echo ""
echo "▶ [2/3] 安装 codex-ralph skill..."
RALPH_DIR="$HOME/.codex/skills/codex-ralph"
if [ -d "$RALPH_DIR" ]; then
    echo "  已存在，执行 git pull 更新..."
    git -C "$RALPH_DIR" pull --ff-only 2>/dev/null || echo "  （已是最新或无网络）"
else
    git clone https://github.com/ammarshah1n/codex-ralph "$RALPH_DIR"
    echo "  ✓ codex-ralph 安装到 $RALPH_DIR"
fi

# ── 3. 克隆 long-running-coding-loop ─────────────────────────
echo ""
echo "▶ [3/3] 克隆 long-running-coding-loop..."
LOOP_DIR="$HOME/github/long-running-coding-loop"
if [ -d "$LOOP_DIR" ]; then
    echo "  已存在，执行 git pull 更新..."
    git -C "$LOOP_DIR" pull --ff-only 2>/dev/null || echo "  （已是最新或无网络）"
else
    git clone https://github.com/zalan159/long-running-coding-loop "$LOOP_DIR"
    echo "  ✓ 克隆到 $LOOP_DIR"
fi

# ── 安装安全规则 ───────────────────────────────────────────────
HARNESS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "$HARNESS_DIR/rules/safety.md" ]; then
    mkdir -p "$HOME/.codex/rules"
    cp "$HARNESS_DIR/rules/safety.md" "$HOME/.codex/rules/harness-safety.md"
    echo ""
    echo "✓ 安全规则已安装到 ~/.codex/rules/harness-safety.md"
fi

# ── 完成 ──────────────────────────────────────────────────────
echo ""
echo "╔══════════════════════════════════════════════════════════╗"
echo "║  ✅ 安装完成！                                           ║"
echo "║                                                          ║"
echo "║  验证安装：                                              ║"
echo "║    source ~/.nvm/nvm.sh && omx --version                ║"
echo "║    ls ~/.codex/skills/codex-ralph/scripts/ralph.sh      ║"
echo "║                                                          ║"
echo "║  ⚠️  注意：omx setup 需要在【你的项目目录】下运行，     ║"
echo "║     不要在 harness-codex 目录下运行。                   ║"
echo "║                                                          ║"
echo "║  下一步：                                                ║"
echo "║    cd ~/github/your-project                             ║"
echo "║    source ~/.nvm/nvm.sh                                 ║"
echo "║    omx setup                  ← 首次在项目内初始化      ║"
echo "║    cat ~/github/harness-codex/TUTORIAL.md               ║"
echo "╚══════════════════════════════════════════════════════════╝"
