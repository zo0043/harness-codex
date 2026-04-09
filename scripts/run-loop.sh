#!/usr/bin/env bash
# scripts/run-loop.sh — 启动 long-running-coding-loop（结构化任务循环）
#
# 用法（在你的项目目录下运行）：
#   1. 准备 tasks.json（参考 templates/tasks.json.example）
#   2. cd ~/github/your-project
#   3. ~/github/harness-codex/scripts/run-loop.sh
#
# 可选参数（透传给 run_codex.py）：
#   --task TASK_ID    只运行指定任务
#   --dry-run         预览任务，不实际执行
#   --reset TASK_ID   重置卡住的任务状态
#   --safe            每步操作需手动确认
#
# 设计说明：
#   run_codex.py 通过 SCRIPT_DIR 自动推断 PROJECT_ROOT。
#   为使其正确指向用户项目，本脚本将 run_codex.py 复制到
#   项目内的 agent-loop/ 目录（一次性），再从项目根运行。
#   tasks.json 在 agent-loop/ 内，完成后同步回项目根。

set -euo pipefail

# ── 激活 nvm ──────────────────────────────────────────────────
export NVM_DIR="$HOME/.nvm"
# shellcheck source=/dev/null
source "$NVM_DIR/nvm.sh"

LOOP_DIR="$HOME/github/long-running-coding-loop"
RUNNER_SRC="$LOOP_DIR/agent-loop/run_codex.py"
LOCAL_AGENT_DIR="agent-loop"
LOCAL_RUNNER="$LOCAL_AGENT_DIR/run_codex.py"
LOCAL_TASKS="$LOCAL_AGENT_DIR/tasks.json"

# ── 检查 long-running-coding-loop 已安装 ─────────────────────
if [ ! -f "$RUNNER_SRC" ]; then
    echo "❌ long-running-coding-loop 未找到：$RUNNER_SRC"
    echo "   请先运行 setup.sh"
    exit 1
fi

# ── 检查项目根目录有 tasks.json ───────────────────────────────
if [ ! -f "tasks.json" ] && [ ! -f "$LOCAL_TASKS" ]; then
    echo "❌ 当前目录没有 tasks.json"
    echo ""
    echo "   快速创建："
    echo "   cp ~/github/harness-codex/templates/tasks.json.example tasks.json"
    echo "   vim tasks.json    ← 填入你的任务"
    exit 1
fi

# ── 检查 git 仓库 ─────────────────────────────────────────────
if ! git rev-parse --git-dir &>/dev/null; then
    echo "⚠️  需要 git 仓库（用于保存进度 commit）"
    git init && git add -A && \
        git commit -m "chore: init for long-running-loop" 2>/dev/null || \
        git commit --allow-empty -m "chore: init empty repo"
    echo "✓ git 仓库已初始化"
fi

# ── BUG FIX: 将 run_codex.py 复制到项目内 ───────────────────
# run_codex.py 里 PROJECT_ROOT = Path(__file__).resolve().parent.parent
# 必须让脚本位于项目内的 agent-loop/ 才能正确推断 PROJECT_ROOT
mkdir -p "$LOCAL_AGENT_DIR"
if [ ! -f "$LOCAL_RUNNER" ] || \
   [ "$RUNNER_SRC" -nt "$LOCAL_RUNNER" ]; then
    cp "$RUNNER_SRC" "$LOCAL_RUNNER"
    echo "✓ 已将 run_codex.py 复制到 $LOCAL_RUNNER"
fi

# ── 同步 tasks.json 到 agent-loop/ ───────────────────────────
if [ -f "tasks.json" ] && [ ! -f "$LOCAL_TASKS" ]; then
    cp "tasks.json" "$LOCAL_TASKS"
    echo "✓ tasks.json 已复制到 $LOCAL_TASKS"
elif [ -f "tasks.json" ] && [ "tasks.json" -nt "$LOCAL_TASKS" ]; then
    echo "⚠️  项目根的 tasks.json 比 agent-loop/tasks.json 更新，合并..."
    cp "tasks.json" "$LOCAL_TASKS"
fi

# ── 注册退出清理：运行结束后同步状态回项目根 ─────────────────
sync_back() {
    if [ -f "$LOCAL_TASKS" ]; then
        cp "$LOCAL_TASKS" "tasks.json"
        echo ""
        echo "✓ tasks.json 已从 agent-loop/ 同步回项目根"
    fi
}
trap sync_back EXIT INT TERM

# ── 显示当前任务状态 ──────────────────────────────────────────
echo ""
echo "📊 当前任务状态："
python3 - << 'PYEOF'
import json, sys
try:
    tasks = json.load(open("agent-loop/tasks.json"))["tasks"]
    icons = {"done": "✅", "in_progress": "🔄", "blocked": "❌", "pending": "⏳", "failed": "🔁"}
    for t in tasks:
        status = t.get("status", "pending")
        attempts = t.get("attempts", 0)
        max_att = t.get("max_attempts", 5)
        icon = icons.get(status, "⏳")
        name = t["name"][:35]
        print(f"  {icon} [{t['id']}] {name:35s} {status:12s} {attempts}/{max_att}")
except Exception as e:
    print(f"  ⚠️  读取 tasks.json 失败: {e}", file=sys.stderr)
PYEOF

echo ""
echo "╔══════════════════════════════════════════════╗"
echo "║  long-running-coding-loop                    ║"
echo "║  项目：$(pwd | xargs basename)               "
echo "║  日志：$(pwd)/agent-loop/loop.log            "
echo "╚══════════════════════════════════════════════╝"
echo ""
echo "ℹ  监控：~/github/harness-codex/scripts/monitor.sh loop"
echo "ℹ  实时日志：tail -f agent-loop/loop.log"
echo ""

# ── 运行（不用 exec，确保 trap 能触发）────────────────────────
python3 "$LOCAL_RUNNER" "$@"
