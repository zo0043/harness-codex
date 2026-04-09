#!/usr/bin/env bash
# scripts/monitor.sh — 监控自主执行状态
#
# 用法（在你的项目目录下运行）：
#   ~/github/harness-codex/scripts/monitor.sh ralph     # codex-ralph 进度
#   ~/github/harness-codex/scripts/monitor.sh loop      # long-running-loop 进度
#   ~/github/harness-codex/scripts/monitor.sh log ralph  # 实时尾追 ralph 日志
#   ~/github/harness-codex/scripts/monitor.sh log loop   # 实时尾追 loop 日志
#   ~/github/harness-codex/scripts/monitor.sh git        # 最近自动提交

set -euo pipefail

MODE="${1:-ralph}"

case "$MODE" in

    # ── codex-ralph 进度 ───────────────────────────────────────
    ralph)
        PROGRESS=".codex/ralph/prd.json"
        EVENTS=".codex/ralph/events.log"

        if [ ! -f "$PROGRESS" ]; then
            echo "❌ 没有找到 ralph 进度文件：$PROGRESS"
            echo "   请先在项目目录下运行：scripts/run-ralph.sh --prd-file PRD.md"
            exit 1
        fi

        echo "╔════════════════════════════════════════╗"
        echo "║  codex-ralph 执行状态                  ║"
        echo "║  $(date '+%Y-%m-%d %H:%M:%S')          ║"
        echo "║  项目：$(pwd | xargs basename)          ║"
        echo "╚════════════════════════════════════════╝"
        echo ""

        total=$(jq '.userStories | length' "$PROGRESS")
        done_count=$(jq '[.userStories[] | select(.passes == true)] | length' "$PROGRESS")
        pending=$(jq '[.userStories[] | select(.passes == false)] | length' "$PROGRESS")
        echo "📊 总览：总计 $total | ✅ 已完成 $done_count | ⏳ 待执行 $pending"
        echo ""
        echo "📋 详细状态："
        jq -r '.userStories[] |
            (.passes | if . then "✅" else "⏳" end) + "  " +
            (.id // "N/A") + "  " +
            (.description[:60])' "$PROGRESS"
        echo ""

        if [ -f "$EVENTS" ]; then
            echo "🕐 最近 5 条事件："
            tail -5 "$EVENTS"
        fi
        ;;

    # ── long-running-loop 进度 ────────────────────────────────
    loop)
        # BUG FIX: 读取 agent-loop/tasks.json（loop 实际更新这里）
        # 如果 agent-loop/ 不存在，回退到 tasks.json
        if [ -f "agent-loop/tasks.json" ]; then
            TASKS="agent-loop/tasks.json"
        elif [ -f "tasks.json" ]; then
            TASKS="tasks.json"
            echo "⚠️  读取项目根 tasks.json（loop 未运行过，或已同步）"
        else
            echo "❌ 没有找到 tasks.json"
            echo "   请先创建：cp ~/github/harness-codex/templates/tasks.json.example tasks.json"
            exit 1
        fi

        LOG="agent-loop/loop.log"

        echo "╔════════════════════════════════════════╗"
        echo "║  long-running-loop 执行状态            ║"
        echo "║  $(date '+%Y-%m-%d %H:%M:%S')          ║"
        echo "║  项目：$(pwd | xargs basename)          ║"
        echo "╚════════════════════════════════════════╝"
        echo ""

        python3 - "$TASKS" << 'PYEOF'
import json, sys
try:
    tasks = json.load(open(sys.argv[1]))["tasks"]
    done = sum(1 for t in tasks if t.get("status") == "done")
    total = len(tasks)
    print(f"📊 总览：总计 {total} | ✅ 已完成 {done} | ⏳ 待执行 {total - done}")
    print()
    print("📋 详细状态：")
    icons = {"done": "✅", "in_progress": "🔄", "blocked": "❌", "pending": "⏳", "failed": "🔁"}
    for t in tasks:
        s = t.get("status", "pending")
        icon = icons.get(s, "⏳")
        name = t["name"][:38]
        att = t.get("attempts", 0)
        max_att = t.get("max_attempts", 5)
        print(f"  {icon} [{t['id']}] {name:38s} {s:12s} 尝试:{att}/{max_att}")
except Exception as e:
    print(f"❌ 读取失败: {e}", file=sys.stderr)
    sys.exit(1)
PYEOF

        echo ""
        if [ -f "$LOG" ]; then
            echo "🕐 最近 5 行日志（$LOG）："
            tail -5 "$LOG"
        fi
        ;;

    # ── 实时日志尾追 ──────────────────────────────────────────
    log)
        TARGET="${2:-ralph}"
        case "$TARGET" in
            ralph)
                LOG_FILE=".codex/ralph/run.log"
                EVENT_FILE=".codex/ralph/events.log"
                if [ -f "$EVENT_FILE" ]; then
                    echo "📡 实时事件日志：$EVENT_FILE（Ctrl+C 退出）"
                    tail -f "$EVENT_FILE"
                elif [ -f "$LOG_FILE" ]; then
                    echo "📡 实时运行日志：$LOG_FILE（Ctrl+C 退出）"
                    tail -f "$LOG_FILE"
                else
                    echo "❌ 日志文件不存在，请先运行 run-ralph.sh"
                    exit 1
                fi
                ;;
            loop)
                LOG_FILE="agent-loop/loop.log"
                if [ -f "$LOG_FILE" ]; then
                    echo "📡 实时日志：$LOG_FILE（Ctrl+C 退出）"
                    tail -f "$LOG_FILE"
                else
                    echo "❌ 日志文件不存在，请先运行 run-loop.sh"
                    exit 1
                fi
                ;;
            *)
                if [ -f "$TARGET" ]; then
                    tail -f "$TARGET"
                else
                    echo "❌ 文件不存在：$TARGET"
                    exit 1
                fi
                ;;
        esac
        ;;

    # ── git 提交历史 ──────────────────────────────────────────
    git)
        echo "📝 最近 10 次自动提交："
        git log --oneline -10 2>/dev/null || echo "（非 git 仓库或无提交）"
        ;;

    *)
        echo "用法：monitor.sh [ralph|loop|log [ralph|loop]|git]"
        exit 1
        ;;
esac
