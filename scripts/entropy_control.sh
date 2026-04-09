#!/usr/bin/env bash
# scripts/entropy_control.sh — 上下文熵控制（防 context 爆满）
# 受 HKUDS/OpenHarness 启发
#
# 用法（在你的项目目录下运行）：
#   ~/github/harness-codex/scripts/entropy_control.sh         # 自动清理（超阈值触发）
#   ~/github/harness-codex/scripts/entropy_control.sh --force  # 强制清理

set -euo pipefail

FORCE="${1:-}"
MAX_LOG_LINES=500
KEEP_LINES=100
ARCHIVE_DIR=".codex/harness/archives"

# BUG FIX: 使用正确的脚本目录解析 heartbeat.py 路径
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HEARTBEAT_PY="$SCRIPT_DIR/heartbeat.py"

mkdir -p "$ARCHIVE_DIR"

echo "🧹 entropy_control — 上下文熵控制"
echo "   时间：$(date '+%Y-%m-%d %H:%M:%S')"
echo "   项目：$(pwd | xargs basename)"
echo ""

# ── 待检查的日志文件 ───────────────────────────────────────────
LOG_FILES=(
    ".codex/ralph/run.log"
    ".codex/ralph/events.log"
    ".codex/harness/progress.md"
    "agent-loop/loop.log"
    "loop.log"
    "logs/service.log"
)

# 追加用户项目日志
while IFS= read -r -d '' f; do
    LOG_FILES+=("$f")
done < <(find . -maxdepth 3 -name "*.log" \
    -not -path "./.git/*" \
    -not -path "./agent-loop/*" \
    -print0 2>/dev/null)

CLEANED=0
TOTAL_SAVED_LINES=0

for log_file in "${LOG_FILES[@]}"; do
    [ -f "$log_file" ] || continue
    line_count=$(wc -l < "$log_file" 2>/dev/null || echo 0)

    if [ "$line_count" -le "$MAX_LOG_LINES" ] && [ -z "$FORCE" ]; then
        continue
    fi

    echo "  📦 压缩 $log_file（${line_count} 行 → 保留 ${KEEP_LINES} 行）..."
    archive_name="$ARCHIVE_DIR/$(basename "$log_file")_$(date +%Y%m%d_%H%M%S).gz"
    gzip -c "$log_file" > "$archive_name"
    tail -n "$KEEP_LINES" "$log_file" > "${log_file}.tmp"
    mv "${log_file}.tmp" "$log_file"

    saved=$((line_count - KEEP_LINES))
    TOTAL_SAVED_LINES=$((TOTAL_SAVED_LINES + saved))
    CLEANED=$((CLEANED + 1))
    echo "    ✓ 归档到 $archive_name"
done

# ── 清理旧评估报告 ─────────────────────────────────────────────
EVAL_DIR=".codex/harness"
eval_reports=$(find "$EVAL_DIR" -maxdepth 1 -name "eval_report*.json" 2>/dev/null | wc -l || echo 0)
if [ "$eval_reports" -gt 10 ]; then
    echo "  📦 归档旧 eval 报告（共 $eval_reports 个，保留最新 5 个）..."
    find "$EVAL_DIR" -maxdepth 1 -name "eval_report*.json" | \
        sort | head -n -5 | \
        while read -r f; do mv "$f" "$ARCHIVE_DIR/"; done
fi

# ── 清理旧审查报告 ─────────────────────────────────────────────
REVIEW_DIR=".codex/harness/reviews"
if [ -d "$REVIEW_DIR" ]; then
    review_count=$(find "$REVIEW_DIR" -name "*.md" 2>/dev/null | wc -l || echo 0)
    if [ "$review_count" -gt 20 ]; then
        echo "  📦 归档旧审查报告（保留最新 10 个）..."
        find "$REVIEW_DIR" -name "*.md" | \
            sort | head -n -10 | \
            while read -r f; do mv "$f" "$ARCHIVE_DIR/"; done
    fi
fi

# ── 生成 Context 摘要（供 Agent session 恢复时阅读）─────────────
SUMMARY_FILE=".codex/harness/context_summary.md"
{
    echo "# Context 摘要（$(date '+%Y-%m-%d %H:%M:%S') 生成）"
    echo ""
    echo "> 此文件由 entropy_control.sh 生成，用于 session 恢复时快速了解项目状态。"
    echo ""
    echo "## 清理统计"
    echo "- 清理文件数：$CLEANED"
    echo "- 节省行数：$TOTAL_SAVED_LINES"
    echo ""
    echo "## Harness 状态"
    # BUG FIX: 使用正确的 heartbeat.py 路径
    if [ -f "$HEARTBEAT_PY" ]; then
        python3 "$HEARTBEAT_PY" status 2>/dev/null || echo "（heartbeat 未初始化，使用 python3 scripts/heartbeat.py init）"
    else
        echo "（heartbeat.py 未找到：$HEARTBEAT_PY）"
    fi
    echo ""
    echo "## 最近 Git 提交"
    git log --oneline -5 2>/dev/null || echo "（非 git 仓库）"
    echo ""
    echo "## 项目文件概览"
    find . -maxdepth 3 \
        \( -name "*.py" -o -name "*.ts" -o -name "*.js" -o -name "*.java" -o -name "*.go" \) \
        -not -path "./.git/*" \
        -not -path "./node_modules/*" \
        -not -path "./agent-loop/*" \
        2>/dev/null | sort | head -20
} > "$SUMMARY_FILE"

echo ""
echo "✓ entropy_control 完成"
echo "  清理文件：$CLEANED 个 | 节省行数：$TOTAL_SAVED_LINES"
echo "  Context 摘要：$SUMMARY_FILE"
