#!/usr/bin/env bash
# scripts/start-session.sh — 启动 oh-my-codex 交互式工作会话
#
# 用法：
#   cd ~/github/your-project
#   ~/github/harness-codex/scripts/start-session.sh
#
# 启动后在 omx 内执行：
#   $deep-interview "描述你想构建的系统"   ← 头脑风暴
#   $ralplan "确认方案，审查技术路径"       ← 生成技术规划
#   $ralph "按计划执行直到完成"             ← 自主循环执行
#   $team 3:executor "并行执行大任务"       ← 可选：多 agent 并行

set -euo pipefail

# 激活 nvm
export NVM_DIR="$HOME/.nvm"
# shellcheck source=/dev/null
source "$NVM_DIR/nvm.sh"

# 检查 omx 是否安装
if ! command -v omx &>/dev/null; then
    echo "❌ omx 未安装，请先运行 setup.sh"
    exit 1
fi

# 确认在项目目录下（有 AGENTS.md 或 CLAUDE.md 为佳）
if [ ! -f "AGENTS.md" ] && [ ! -f "CLAUDE.md" ] && [ ! -f "package.json" ] && [ ! -f "pom.xml" ] && [ ! -f "requirements.txt" ]; then
    echo "⚠️  当前目录似乎不是项目目录：$(pwd)"
    echo "   建议先 cd 到你的项目目录再启动"
    read -r -p "   继续？[y/N] " confirm
    [[ "$confirm" =~ ^[Yy]$ ]] || exit 0
fi

echo ""
echo "╔════════════════════════════════════════════╗"
echo "║  启动 oh-my-codex 工作会话                 ║"
echo "║  项目：$(pwd | sed 's|.*/||')                "
echo "╚════════════════════════════════════════════╝"
echo ""
echo "📋 快速工作流提示："
echo "  1. 头脑风暴：\$deep-interview \"我想构建XXX\""
echo "  2. 技术规划：\$ralplan \"审批方案和技术路径\""
echo "  3. 自主执行：\$ralph \"按计划执行直到完成\""
echo "  4. 并行执行：\$team 3:executor \"并行执行\""
echo ""

# 启动 omx（madmax=使用最强上下文，high=高推理级别）
exec omx --madmax --high
