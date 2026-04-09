#!/usr/bin/env bash
# scripts/harness_review.sh — 4视角代码审查
# 受 claude-code-harness 启发
#
# 用法（在你的项目目录下运行）：
#   ~/github/harness-codex/scripts/harness_review.sh          # 审查最近修改的文件
#   ~/github/harness-codex/scripts/harness_review.sh src/     # 审查指定目录
#   ~/github/harness-codex/scripts/harness_review.sh src/main.py  # 审查单个文件
#
# 审查维度（对应 claude-code-harness 的4视角）：
#   🔒 Security  — 安全漏洞、注入风险、敏感数据暴露
#   🧠 Logic     — 逻辑错误、边界条件、异常处理
#   📐 Quality   — 代码质量、设计模式、可维护性
#   ⚡ Performance — 性能瓶颈、低效算法、内存泄漏

set -euo pipefail

# ── 激活 nvm ──────────────────────────────────────────────────
export NVM_DIR="$HOME/.nvm"
# shellcheck source=/dev/null
source "$NVM_DIR/nvm.sh"

TARGET="${1:-.}"
REVIEW_DIR=".codex/harness/reviews"
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
REPORT_FILE="$REVIEW_DIR/review_$TIMESTAMP.md"

# ── BUG FIX: 用 codex exec 代替不存在的 codex -p ─────────────
if ! command -v codex &>/dev/null; then
    echo "❌ codex 未找到，请先执行：source ~/.nvm/nvm.sh"
    exit 1
fi

mkdir -p "$REVIEW_DIR"

# ── 获取审查目标文件列表 ──────────────────────────────────────
if [ -d "$TARGET" ]; then
    # 优先用 git 变更文件
    FILES=$(git diff --name-only HEAD~1 HEAD 2>/dev/null | \
            grep -E '\.(py|js|ts|java|go|rs|rb|php|swift|kt)$' | \
            head -15 || true)
    if [ -z "$FILES" ]; then
        # 回退：最近修改的代码文件
        FILES=$(find "$TARGET" \
            -name "*.py" -o -name "*.ts" -o -name "*.js" \
            -o -name "*.java" -o -name "*.go" 2>/dev/null | \
            xargs ls -t 2>/dev/null | head -10 || true)
    fi
else
    FILES="$TARGET"
fi

if [ -z "$FILES" ]; then
    echo "⚠️  没有找到可审查的代码文件"
    exit 0
fi

echo ""
echo "╔═══════════════════════════════════════╗"
echo "║  4 视角代码审查                       ║"
echo "║  项目：$(pwd | xargs basename)         ║"
echo "╚═══════════════════════════════════════╝"
echo ""
echo "📁 审查目标："
echo "$FILES" | sed 's/^/  - /'
echo ""

# ── 写报告头 ──────────────────────────────────────────────────
cat > "$REPORT_FILE" << EOF
# 代码审查报告

**时间**：$(date '+%Y-%m-%d %H:%M:%S')
**项目**：$(pwd | xargs basename)

**审查文件**：
$(echo "$FILES" | sed 's/^/- /')

---

EOF

# ── 读取文件内容（供审查使用）────────────────────────────────
FILE_CONTENT=""
while IFS= read -r f; do
    [ -f "$f" ] || continue
    FILE_CONTENT+="
=== 文件: $f ===
$(head -200 "$f" 2>/dev/null || echo '（无法读取）')
"
done <<< "$FILES"

# ── 执行 4 视角审查 ───────────────────────────────────────────
run_review() {
    local perspective="$1"
    local focus="$2"
    local icon="$3"

    echo "$icon [$perspective] 审查中..."

    local prompt="你是一个专业的${perspective}代码审查员。

以下是需要审查的代码：

${FILE_CONTENT}

请重点检查：${focus}

**规则**：
- 只报告置信度 > 80% 的真实问题，跳过风格偏好
- 每个问题必须包含：文件名:行号（估算）、问题描述、修复建议
- 如果没有问题，直接说「未发现${perspective}问题」

**输出格式**：
## 发现的问题
- [HIGH/MED/LOW] \`文件名:行号\` — 问题描述 → 修复：建议方案

## 总结
一句话评价。"

    # BUG FIX: 使用 codex exec 代替不存在的 codex -p
    # codex exec 支持从 stdin 读取 prompt（用 - 或直接 pipe）
    local result
    result=$(echo "$prompt" | codex exec \
        -c 'sandbox_permissions=["disk-full-read-access"]' \
        2>/dev/null \
        || echo "⚠️  codex exec 执行失败，跳过此视角（检查 codex auth）")

    # 追加到报告
    cat >> "$REPORT_FILE" << SECTION

## ${icon} ${perspective} 审查

${result}

---

SECTION

    echo "  ✓ $perspective 完成"
}

run_review "Security（安全）" \
    "SQL注入/命令注入、硬编码密钥/密码、不安全随机数、权限越界、敏感数据日志泄露、CORS配置错误、输入验证缺失" \
    "🔒"

run_review "Logic（逻辑）" \
    "空指针/空值处理、边界条件(off-by-one)、并发竞争条件、异常处理完整性、资源是否正确关闭、返回值是否被忽略" \
    "🧠"

run_review "Quality（质量）" \
    "重复代码(DRY违反)、函数过长(>50行)、魔法数字、命名不清晰、注释与代码不一致、过度复杂嵌套(>3层)" \
    "📐"

run_review "Performance（性能）" \
    "循环内数据库查询(N+1)、不必要全量加载(SELECT *)、缺少缓存、内存泄漏、低效数据结构选择" \
    "⚡"

# ── 汇总 ──────────────────────────────────────────────────────
HIGH_COUNT=$(grep -c '\[HIGH\]' "$REPORT_FILE" 2>/dev/null || echo 0)
MED_COUNT=$(grep -c '\[MED\]' "$REPORT_FILE" 2>/dev/null || echo 0)
LOW_COUNT=$(grep -c '\[LOW\]' "$REPORT_FILE" 2>/dev/null || echo 0)

cat >> "$REPORT_FILE" << EOF

## 汇总

| 严重程度 | 数量 |
|----------|------|
| 🔴 HIGH  | $HIGH_COUNT |
| 🟡 MED   | $MED_COUNT |
| 🟢 LOW   | $LOW_COUNT |

**结论**：$([ "$HIGH_COUNT" -eq "0" ] && echo "无高危问题，可以继续" || echo "存在 $HIGH_COUNT 个高危问题，建议修复后再提交")
EOF

echo ""
echo "══════════════════════════════"
echo "审查完成"
echo "  🔴 HIGH: $HIGH_COUNT  🟡 MED: $MED_COUNT  🟢 LOW: $LOW_COUNT"
echo "  报告：$REPORT_FILE"
echo ""

[ "$HIGH_COUNT" -eq "0" ] || exit 1
