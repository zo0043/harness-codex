# harness-codex 完整使用教程

> 适用环境：RB 服务器（Ubuntu 24.04）  
> Codex CLI: `@openai/codex@0.118.0`，后端：octopus（`gpt-5.3-codex`）

---

## 目录

1. [核心概念](#1-核心概念)
2. [安装验证](#2-安装验证)
3. [工作流 A — omx 交互式](#3-工作流-a--omx-交互式推荐用于探索期)
4. [工作流 B — codex-ralph](#4-工作流-b--codex-ralph推荐用于执行期)
5. [工作流 C — long-running-loop](#5-工作流-c--long-running-loop结构化任务)
6. [工作流 D — OpenHarness 高级模式](#6-工作流-d--openharness-高级模式)
7. [监控和恢复](#7-监控和恢复)
8. [代码审查](#8-代码审查)
9. [故障排查](#9-故障排查)

---

## 1. 核心概念

### 工具职责分工

```
omx ($deep-interview)  ←→  你（确认需求）
omx ($ralplan)         →    技术方案
         ↓ 你确认
omx ($ralph)           →  自主执行（小项目，1-2小时）
codex-ralph            →  自主执行（中大项目，5-15小时）✓ 推荐
long-running-loop      →  自主执行（工程任务，精确控制）
```

### 何时选择哪个工具

| 场景 | 工具 | 原因 |
|------|------|------|
| 需求还不清晰，需要讨论 | omx | `$deep-interview` 主动提问澄清 |
| 中大型项目，跑整晚 | **codex-ralph** | 断点恢复，PRD驱动，最成熟 |
| 任务边界极清晰，工程化 | long-running-loop | JSON定义，分层测试 |
| 以上都跑完后复查 | harness_review.sh | 4视角代码审查 |

### 关键文件位置（在你的项目目录里）

```
your-project/
├── PRD.md                      ← 给 codex-ralph 的需求（你写）
├── tasks.json                  ← 给 long-running-loop 的任务（你写）
├── mission.md                  ← 高级模式：项目使命（你写）
├── eval_criteria.md            ← 高级模式：验证标准（你写）
├── agent-loop/                 ← run-loop.sh 自动创建
│   ├── run_codex.py            ← 从 long-running-loop 复制来的
│   ├── tasks.json              ← loop 实际读写这里
│   └── loop.log               ← 执行日志
└── .codex/
    ├── ralph/
    │   ├── prd.json            ← codex-ralph 进度（自动生成）
    │   └── events.log          ← ralph 事件日志
    └── harness/
        ├── heartbeat.json      ← OpenHarness 状态（你用 heartbeat.py 管理）
        └── eval_report.json    ← harness_eval.py 输出的验证报告
```

---

## 2. 安装验证

### 2.1 运行 setup.sh（首次）

```bash
cd ~/github/harness-codex
bash setup.sh
```

安装内容：omx、codex-ralph、long-running-coding-loop、安全规则

### 2.2 验证安装

```bash
# 激活 nvm（每次新终端都需要，或加到 ~/.bashrc）
source ~/.nvm/nvm.sh

# 验证各工具
omx --version
codex --version
ls ~/.codex/skills/codex-ralph/scripts/ralph.sh
ls ~/github/long-running-coding-loop/agent-loop/run_codex.py
```

### 2.3 验证 octopus 后端

```bash
# 确认后端可用
curl -s http://23.95.170.17:38898/v1/models | python3 -c "import json,sys; d=json.load(sys.stdin); [print(m['id']) for m in d.get('data',[])]"

# 确认 codex 配置
cat ~/.codex/config.toml | grep -E 'model|base_url'
```

期望输出：
```
model = "gpt-5.3-codex"
base_url = "http://23.95.170.17:38898/v1"
```

---

## 3. 工作流 A — omx 交互式（推荐用于探索期）

适合：需求还不清楚，想先和 AI 讨论确认后再执行。

### Step 1：进入项目，初始化 omx

```bash
cd ~/github/your-project

# 首次在此项目使用 omx，需要初始化（只需一次）
source ~/.nvm/nvm.sh
omx setup

# 启动会话
omx --madmax --high
```

> `--madmax`：使用最大上下文窗口  
> `--high`：使用高推理级别

### Step 2：头脑风暴（$deep-interview）

在 omx 会话内输入：
```
$deep-interview "我想构建一个实时库存管理系统，支持多仓库，供电商用"
```

omx 会主动问你问题，类似：
- 预期用户规模？峰值 QPS？
- 需要实时推送还是定时同步？
- 技术栈偏好？

**你只需回答问题**，直到需求清晰为止。通常 5-10 轮对话。

### Step 3：技术规划（$ralplan）

```
$ralplan "基于以上讨论，生成技术方案和实施计划"
```

omx 输出：
- 技术选型（含理由）
- 系统架构
- 分阶段实施计划
- 风险评估

**仔细阅读方案，决定是否调整。**

### Step 4A：直接在 omx 内执行（小项目）

```
$ralph "按上面确认的方案实现，直到全部完成"
```

适合：预计 1-2 小时内完成的小项目。会话中断进度可能丢失。

### Step 4B：导出方案到 PRD.md，然后用 codex-ralph（推荐）

```
把上面的技术方案整理成 PRD.md 格式，我要用 codex-ralph 跑
```

omx 帮你生成 PRD.md，然后：
```bash
# 退出 omx（Ctrl+C 或 exit）
# 回到终端，运行 codex-ralph
~/github/harness-codex/scripts/run-ralph.sh --prd-file PRD.md
```

---

## 4. 工作流 B — codex-ralph（推荐用于执行期）

适合：需求已确认，想无人值守跑 5-15 小时。

### Step 1：准备 PRD.md

```bash
cd ~/github/your-project

# 从模板开始
cp ~/github/harness-codex/templates/PRD.md.example PRD.md
vim PRD.md  # 或 nano、code 等
```

**PRD.md 写法要点：**

```markdown
# PRD — 库存管理系统

## 技术栈
- Python 3.12 + FastAPI
- SQLite（via SQLAlchemy）
- pytest

## Story 1：用户登录（优先级最高）

**验收标准**：
- POST /login 接收 {email, password}
- 返回 JWT token，有效期 24 小时
- 密码错误返回 401

**技术要点**：
- 文件：src/auth.py、src/models.py
- 密码用 bcrypt 加密（passlib[bcrypt]）
- JWT 用 python-jose
- 依赖安装：pip install python-jose[cryptography] passlib[bcrypt]

## Story 2：库存查询
...（每个 story 都要写清楚：文件路径、接口格式、验收标准）
```

**关键原则**：每个 Story 要写得像给一个陌生程序员的任务书——
涉及的**文件路径**、**接口格式**、**依赖库**都要写清楚。

### Step 2：初始化 git

```bash
git init
git add -A
git commit -m "chore: init project for codex-ralph"
```

### Step 3：启动 ralph

```bash
# 基本启动
~/github/harness-codex/scripts/run-ralph.sh --prd-file PRD.md

# 带验证命令（推荐）
~/github/harness-codex/scripts/run-ralph.sh \
    --prd-file PRD.md \
    --verify "pytest tests/" \
    --verify "python3 -c 'import src.main'"

# 指定最大迭代次数（默认 200）
~/github/harness-codex/scripts/run-ralph.sh \
    --prd-file PRD.md \
    --max-iterations 300 \
    --max-attempts 3
```

**然后走开，几小时后回来查结果。**

ralph 的执行流程：
```
读 PRD.md → 拆解为 prd.json（Stories）
  → 取第一个未完成 Story
  → codex 实现代码
  → 运行验证命令（--verify）
  → PASS → git commit → 下一个 Story
  → FAIL → 重试（最多 max-attempts 次）→ 继续下一个
  → 直到所有 Stories 完成
```

### Step 4：查看结果

```bash
# 方式1：查看进度摘要
~/github/harness-codex/scripts/monitor.sh ralph

# 方式2：查看 git 提交历史（每个 story 一个 commit）
git log --oneline

# 方式3：直接看代码
ls -la
```

### 中断恢复

```bash
# Ctrl+C 中断后，重新运行同样的命令即可
# ralph 读取 .codex/ralph/prd.json，自动跳过已完成的 stories
~/github/harness-codex/scripts/run-ralph.sh --prd-file PRD.md
```

---

## 5. 工作流 C — long-running-loop（结构化任务）

适合：工程任务边界极清晰，需要精确定义每步验证标准。

### Step 1：准备 tasks.json

```bash
cd ~/github/your-project
cp ~/github/harness-codex/templates/tasks.json.example tasks.json
vim tasks.json
```

**tasks.json 写法要点：**

```json
{
  "tasks": [
    {
      "id": "task-001",
      "name": "搭建 FastAPI 项目骨架",
      "description": "...(极其详细的实现说明，包括文件路径、接口定义、代码示例)...",
      "goals_file": "tests/goals/task-001-goals.md",
      "reference_files": [],
      "status": "pending",
      "attempts": 0,
      "max_attempts": 5
    }
  ]
}
```

> `description` 是 codex 唯一的参考，必须极其详细——包含文件路径、代码片段、API 格式。

### Step 2：启动 loop

```bash
cd ~/github/your-project

# 预览任务（不执行）
~/github/harness-codex/scripts/run-loop.sh --dry-run

# 执行所有待完成任务
~/github/harness-codex/scripts/run-loop.sh

# 只执行指定任务
~/github/harness-codex/scripts/run-loop.sh --task task-001

# 重置卡住的任务
~/github/harness-codex/scripts/run-loop.sh --reset task-002
```

**注意**：run-loop.sh 会在你的项目目录内创建 `agent-loop/` 子目录（只有 `run_codex.py` 和 `tasks.json`），这是设计如此，确保 codex 在正确的目录里工作。

### Step 3：监控进度

```bash
# 查看任务状态
~/github/harness-codex/scripts/monitor.sh loop

# 实时日志
~/github/harness-codex/scripts/monitor.sh log loop
# 等价于：tail -f agent-loop/loop.log
```

### 中断恢复

```bash
# 任务状态保存在 agent-loop/tasks.json
# 中断后重新运行即可，已 done 的任务自动跳过
~/github/harness-codex/scripts/run-loop.sh
```

---

## 6. 工作流 D — OpenHarness 高级模式

适合：大型项目，需要跨 session 状态追踪 + 自动服务验证。

### 6.1 准备文件

```bash
cd ~/github/your-project

# 项目使命文件（只读宪法）
cp ~/github/harness-codex/templates/mission.md.example mission.md
vim mission.md

# 验证标准文件
cp ~/github/harness-codex/templates/eval_criteria.md.example eval_criteria.md
vim eval_criteria.md
```

### 6.2 初始化状态机

```bash
python3 ~/github/harness-codex/scripts/heartbeat.py init
python3 ~/github/harness-codex/scripts/heartbeat.py status
```

输出：
```
状态：⏳ idle
任务：无
轮次：0
```

### 6.3 完整循环流程

```bash
# 1. 开始第一个任务
python3 ~/github/harness-codex/scripts/heartbeat.py start "实现用户认证模块"

# 2. 运行 codex-ralph 实现
~/github/harness-codex/scripts/run-ralph.sh --prd-file PRD.md

# 3. 验证服务（实现完成后）
python3 ~/github/harness-codex/scripts/harness_eval.py \
    --url http://localhost:8000/health \
    --test "pytest tests/"

# 4a. 验证通过 → 标记完成，进入下一任务
python3 ~/github/harness-codex/scripts/heartbeat.py done "用户认证模块"
python3 ~/github/harness-codex/scripts/heartbeat.py next

# 4b. 验证失败 → 标记失败，Agent 分析后重试
python3 ~/github/harness-codex/scripts/heartbeat.py fail "pytest 失败：test_login 返回 500"

# 5. session 恢复时（Agent 或你自己）
python3 ~/github/harness-codex/scripts/heartbeat.py context
# 输出当前状态和恢复指令

# 6. 全部完成
python3 ~/github/harness-codex/scripts/heartbeat.py complete
```

### 6.4 自动验证（harness_eval.py）

```bash
# 从 eval_criteria.md 读取所有检查项执行
python3 ~/github/harness-codex/scripts/harness_eval.py --all

# 手动指定
python3 ~/github/harness-codex/scripts/harness_eval.py \
    --url http://localhost:8000/health \
    --test "pytest tests/ -v" \
    --log-file logs/service.log

# 检查输出的评估报告
cat .codex/harness/eval_report.json | python3 -m json.tool | head -30
```

---

## 7. 监控和恢复

### 7.1 查看执行状态

```bash
cd your-project

# codex-ralph 状态
~/github/harness-codex/scripts/monitor.sh ralph

# long-running-loop 状态
~/github/harness-codex/scripts/monitor.sh loop

# git 提交历史（每个 story/task 一次 commit）
~/github/harness-codex/scripts/monitor.sh git
```

### 7.2 实时日志

```bash
# ralph 事件流
~/github/harness-codex/scripts/monitor.sh log ralph

# loop 日志
~/github/harness-codex/scripts/monitor.sh log loop

# 直接 tail
tail -f .codex/ralph/events.log     # ralph
tail -f agent-loop/loop.log         # loop
```

### 7.3 手动干预

**跳过 ralph 中卡住的 Story：**
```bash
# 查看卡住的 story
cat .codex/ralph/prd.json | python3 -c "
import json,sys
d = json.load(sys.stdin)
for s in d['userStories']:
    if not s.get('passes'):
        print(s.get('id','?'), s.get('description','')[:80])
"

# 手动标记为完成（强制跳过）
python3 - << 'EOF'
import json
with open('.codex/ralph/prd.json') as f:
    d = json.load(f)
# 修改指定 story 的 passes 状态
for s in d['userStories']:
    if s.get('id') == 'STORY-003':  # ← 改成你要跳过的 ID
        s['passes'] = True
        print(f"已跳过：{s['id']}")
with open('.codex/ralph/prd.json', 'w') as f:
    json.dump(d, f, indent=2, ensure_ascii=False)
EOF
```

**重置 loop 中卡住的 task：**
```bash
~/github/harness-codex/scripts/run-loop.sh --reset task-002
```

### 7.4 上下文清理（长期运行时）

每隔 4-5 小时运行一次，防止日志过大导致 context 溢出：
```bash
~/github/harness-codex/scripts/entropy_control.sh

# 强制清理（不管行数多少）
~/github/harness-codex/scripts/entropy_control.sh --force
```

---

## 8. 代码审查

在 ralph/loop 执行完后，运行 4 视角代码审查：

```bash
cd your-project

# 审查最近修改的文件（git diff 对比 HEAD~1）
~/github/harness-codex/scripts/harness_review.sh

# 审查指定目录
~/github/harness-codex/scripts/harness_review.sh src/

# 查看审查报告
ls .codex/harness/reviews/
cat .codex/harness/reviews/review_最新时间戳.md
```

4 个视角：
- 🔒 **Security** — 注入、硬编码密钥、权限越界
- 🧠 **Logic** — 空值、边界条件、并发问题
- 📐 **Quality** — 重复代码、函数过长、命名
- ⚡ **Performance** — N+1查询、内存泄漏、低效算法

审查发现 HIGH 问题时退出码为 1，可集成到 CI。

---

## 9. 故障排查

### omx 启动失败

```bash
# 检查是否安装
source ~/.nvm/nvm.sh
which omx
omx --version

# 重新安装
npm install -g oh-my-codex
```

### codex-ralph 启动失败："could not find codex binary"

```bash
# run-ralph.sh 已修复此问题（显式 export CODEX_BIN）
# 如果仍然失败，手动设置：
export CODEX_BIN="$(source ~/.nvm/nvm.sh && which codex)"
bash ~/.codex/skills/codex-ralph/scripts/ralph.sh --prd-file PRD.md
```

### ralph gen-prd 失败："codex produced no output"

```bash
# 检查 octopus 后端
curl http://23.95.170.17:38898/v1/models

# 检查 codex auth
cat ~/.codex/auth.json | python3 -c "import json,sys; d=json.load(sys.stdin); print('auth ok' if d else 'empty auth')"

# 手动测试 codex
source ~/.nvm/nvm.sh
echo "print hello world python" | codex exec -
```

### long-running-loop 任务卡住

```bash
# 查看任务状态
~/github/harness-codex/scripts/monitor.sh loop

# 查看详细日志
cat agent-loop/loop.log | tail -50

# 重置卡住的任务
~/github/harness-codex/scripts/run-loop.sh --reset <task-id>
```

### harness_eval.py HTTP 检查失败

```bash
# 确认服务正在运行
curl -v http://localhost:8000/health

# 如果服务未运行，先启动服务
cd project_src && python3 -m uvicorn src.main:app --reload &

# 再运行验证
python3 ~/github/harness-codex/scripts/harness_eval.py --url http://localhost:8000/health
```

### codex exec 在 harness_review.sh 中失败

```bash
# 测试 codex exec 是否正常工作
echo "list files in current directory" | source ~/.nvm/nvm.sh && codex exec -

# 如果失败，检查 codex 认证
codex login
```

---

## 快速参考卡

```bash
# ── 安装 ──────────────────────────────────────
source ~/.nvm/nvm.sh                      # 激活 nvm（每次新终端）
bash ~/github/harness-codex/setup.sh      # 首次安装

# ── 工作流 A（交互式）────────────────────────
cd your-project && omx --madmax --high
# → $deep-interview "需求" → $ralplan "方案" → $ralph "执行"

# ── 工作流 B（codex-ralph，推荐）─────────────
~/github/harness-codex/scripts/run-ralph.sh --prd-file PRD.md --verify "pytest tests/"
~/github/harness-codex/scripts/monitor.sh ralph
tail -f .codex/ralph/events.log

# ── 工作流 C（long-running-loop）─────────────
~/github/harness-codex/scripts/run-loop.sh
~/github/harness-codex/scripts/monitor.sh loop
tail -f agent-loop/loop.log

# ── 工作流 D（OpenHarness 高级）──────────────
python3 ~/github/harness-codex/scripts/heartbeat.py init
python3 ~/github/harness-codex/scripts/heartbeat.py context  # session 恢复

# ── 验证 ──────────────────────────────────────
python3 ~/github/harness-codex/scripts/harness_eval.py --all
~/github/harness-codex/scripts/harness_review.sh

# ── 维护 ──────────────────────────────────────
~/github/harness-codex/scripts/entropy_control.sh  # 清理日志
git log --oneline -10                              # 查看自动提交
```
