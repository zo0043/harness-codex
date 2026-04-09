# harness-codex

**Codex CLI 全流程自主开发工作集**

三阶段工作流：**头脑风暴 → 技术规划 → 无人值守自主执行**

```
你（描述需求）→ Agent 头脑风暴 → 你确认方案 → Codex 跑几小时 → 你看结果
```

---

## 目录

- [前置条件](#前置条件)
- [安装](#安装)
- [工作流](#工作流)
  - [Phase 1 — 头脑风暴（omx + $deep-interview）](#phase-1--头脑风暴)
  - [Phase 2 — 技术规划（$ralplan）](#phase-2--技术规划)
  - [Phase 3 — 自主执行（三种方案）](#phase-3--自主执行)
- [工具对比](#工具对比)
- [监控和恢复](#监控和恢复)
- [常见问题](#常见问题)

---

## 前置条件

RB 服务器上已满足（无需额外配置）：

| 条件 | 状态 | 说明 |
|------|------|------|
| Codex CLI | ✅ 已装 | `@openai/codex@0.118.0`，via nvm |
| 后端模型 | ✅ 已配置 | octopus 代理，`gpt-5.3-codex` |
| Node.js | ✅ v22.22.1 | via `~/.nvm/nvm.sh` |
| Python 3.12 | ✅ | `/usr/bin/python3` |
| jq / git / curl | ✅ | 系统已装 |

> **注意**：所有工具调用 `codex` CLI 时均自动继承 `~/.codex/config.toml` 中的配置（octopus 后端），**无需设置 OPENAI_API_KEY**。

---

## 安装

```bash
# 克隆本项目（如果还没有）
cd ~/github && git clone <this-repo-url> harness-codex
# 或者已经在 ~/github/harness-codex/

# 一键安装所有工具
cd ~/github/harness-codex
bash setup.sh
```

`setup.sh` 会安装：
1. **oh-my-codex（omx）** — 交互式工作流层（brainstorm + plan）
2. **codex-ralph** — PRD 驱动的自主执行 skill
3. **long-running-coding-loop** — 结构化任务自主循环

安装完成后验证：
```bash
source ~/.nvm/nvm.sh
omx --version   # 应输出版本号
ls ~/.codex/skills/codex-ralph/scripts/ralph.sh  # 应存在
```

---

## 工作流

### Phase 1 — 头脑风暴

**工具**：oh-my-codex（omx）的 `$deep-interview`

```bash
# 进入你的项目目录
cd ~/github/your-project

# 激活 nvm（每次新终端都需要）
source ~/.nvm/nvm.sh

# 启动 omx 会话
omx --madmax --high
```

**在 omx 内执行**：
```
$deep-interview "我想构建一个实时库存管理系统，支持多仓库"
```

`$deep-interview` 会主动问你问题来澄清需求，类似：
- 用户规模多大？
- 需要哪些集成？
- 性能要求？
- 部署环境？

**你的职责**：回答问题，直到需求清晰。

> 快捷方式：如果需求已经清楚，可以跳过 deep-interview，直接进 Phase 2。

---

### Phase 2 — 技术规划

**工具**：oh-my-codex 的 `$ralplan`（在同一个 omx 会话内继续）

```
$ralplan "基于上面的讨论，生成技术方案并列出权衡"
```

`$ralplan` 会输出：
- 技术选型及理由
- 系统架构设计
- 实施阶段划分
- 风险和权衡分析

**你的职责**：阅读方案，确认或修改，然后决定进入哪种执行模式。

> 在确认方案前不要启动自主执行。方案一旦确认，Phase 3 会无人值守跑几小时。

---

### Phase 3 — 自主执行

三种方案，按场景选择：

---

#### 方案 A：`$ralph`（最简单，在 omx 内直接跑）

适合：小到中型项目，需求已在 omx 会话中明确

```
# 在同一个 omx 会话内继续
$ralph "按上面确认的方案执行，直到全部完成"
```

- 继承当前会话上下文
- 自动 plan → implement → test → commit 循环
- 会话中断时进度可能丢失（适合预计 1-2 小时内完成的任务）

---

#### 方案 B：`codex-ralph`（推荐，PRD 驱动，支持中断恢复）

适合：中大型项目，需要跑 5-15 小时，不能中断

**Step 1**：准备 PRD 文件

```bash
# 在你的项目目录创建 PRD.md
cp ~/github/harness-codex/templates/PRD.md.example PRD.md

# 编辑填入你的需求（参考模板中的格式说明）
# 关键：每个 Story 要写清楚文件路径、接口格式、验收标准
vim PRD.md
```

**Step 2**：初始化 git（如果还没有）

```bash
git init
git add -A
git commit -m "chore: init project"
```

**Step 3**：启动 ralph 自主循环

```bash
# 基本用法
~/github/harness-codex/scripts/run-ralph.sh --prd-file PRD.md

# 完整参数（带验证命令）
~/github/harness-codex/scripts/run-ralph.sh \
  --prd-file PRD.md \
  --max-iterations 300 \
  --max-attempts 5 \
  --verify "pytest tests/" \
  --verify "npm run typecheck"
```

**然后去睡觉或忙别的。** ralph 会：
1. 读取 PRD.md，自动拆解成 user stories
2. 逐个 story 实现
3. 运行验证命令
4. 通过后自动 `git commit`
5. 进入下一个 story
6. 每个 story 最多重试 5 次，超过后跳过继续

**中断恢复**：
```bash
# 随时 Ctrl+C 中断，之后再次运行同样的命令即可从上次继续
~/github/harness-codex/scripts/run-ralph.sh --prd-file PRD.md
```

---

#### 方案 C：`long-running-coding-loop`（最结构化，JSON 任务定义）

适合：工程任务明确，需要精确控制每步验证

**Step 1**：创建 tasks.json

```bash
cp ~/github/harness-codex/templates/tasks.json.example tasks.json

# 编辑：每个 task 的 description 字段要极其详细
# 包括：文件路径、接口格式、代码片段、验证命令
vim tasks.json
```

**Step 2**：（可选）定制测试 agent

```bash
mkdir -p .claude/agents
cp ~/github/long-running-coding-loop/agents/test.md .claude/agents/
# 根据你的项目修改测试命令（如 pytest / npm test / mvn test）
vim .claude/agents/test.md
```

**Step 3**：启动循环

```bash
# 预览（不执行）
~/github/harness-codex/scripts/run-loop.sh --dry-run

# 执行所有任务
~/github/harness-codex/scripts/run-loop.sh

# 只执行指定任务
~/github/harness-codex/scripts/run-loop.sh --task task-001

# 重置卡住的任务
~/github/harness-codex/scripts/run-loop.sh --reset task-002
```

执行流程：每个任务走 `Plan → Implement → Compile → Test → (Fix → Retest)* → Commit`

---

## 工具对比

| 维度 | `$ralph`（omx内） | `codex-ralph` | `long-running-loop` |
|------|-------------------|---------------|---------------------|
| **适用场景** | 小项目，快速验证 | 中大型项目 | 工程任务精确控制 |
| **输入格式** | 自然语言描述 | PRD.md（Markdown） | tasks.json（JSON） |
| **中断恢复** | ❌ | ✅ | ✅ |
| **预计时长** | 1-2 小时 | 5-15 小时 | 2-12 小时 |
| **自动 git commit** | ✅ | ✅ | ✅ |
| **测试验证** | 自动 | 自定义命令 | 分层测试策略 |
| **上手难度** | 最低 | 低 | 中 |

---

## 监控和恢复

### 查看 ralph 进度

```bash
cd ~/github/your-project

# 方案 B（codex-ralph）进度
~/github/harness-codex/scripts/monitor.sh ralph

# 方案 C（long-running-loop）进度
~/github/harness-codex/scripts/monitor.sh loop

# 实时日志
~/github/harness-codex/scripts/monitor.sh log ralph
~/github/harness-codex/scripts/monitor.sh log loop

# git 提交历史（查看已完成的 story）
~/github/harness-codex/scripts/monitor.sh git
```

### 手动跳过卡住的 story（codex-ralph）

```bash
# 查看哪个 story 卡住了
cat .codex/ralph/prd.json | jq '.userStories[] | select(.passes == false)'

# 手动标记为完成（跳过）
jq '(.userStories[] | select(.id == "STORY-003")).passes = true' \
  .codex/ralph/prd.json > /tmp/prd_tmp.json && \
  mv /tmp/prd_tmp.json .codex/ralph/prd.json
```

### 中断恢复

所有工具都是 **状态文件驱动**，中断后重新运行同样的命令即可：

```bash
# codex-ralph：重新运行自动从未完成的 story 继续
~/github/harness-codex/scripts/run-ralph.sh --prd-file PRD.md

# long-running-loop：tasks.json 中已完成的 task status=done，自动跳过
~/github/harness-codex/scripts/run-loop.sh
```

---

## 常见问题

### Q: omx 命令找不到

```bash
source ~/.nvm/nvm.sh
which omx   # 如果还找不到，重新运行 setup.sh
```

### Q: codex 调用失败（401 / 模型错误）

```bash
# 检查 octopus 后端是否在运行
curl -s http://23.95.170.17:38898/v1/models | head -50

# 检查 codex 配置
cat ~/.codex/config.toml
```

### Q: ralph 一直重试同一个 story

```bash
# 查看失败原因
tail -50 .codex/ralph/run.log

# 修改 task description 后跳过当前失败，继续下一个
# 参考"手动跳过卡住的 story"
```

### Q: long-running-loop 中 compile 失败

```bash
# 查看详细日志
cat loop.log | grep -A 10 "COMPILE"

# 重置该 task 后重试
~/github/harness-codex/scripts/run-loop.sh --reset <task-id>
```

### Q: 进度文件损坏

```bash
# codex-ralph：检查 JSON 格式
python3 -m json.tool .codex/ralph/prd.json

# tasks.json：检查格式
python3 -m json.tool tasks.json
```

---

## 目录结构参考

```
harness-codex/
├── README.md                    # 本文件
├── setup.sh                     # 一键安装
├── AGENTS.md                    # codex 上下文文件
├── templates/
│   ├── PRD.md.example           # codex-ralph PRD 模板
│   ├── tasks.json.example       # long-running-loop 任务模板
│   └── app_spec.txt.example     # nonstop-agent 规格模板
└── scripts/
    ├── start-session.sh         # 启动 omx 交互会话
    ├── run-ralph.sh             # 启动 codex-ralph 自主循环
    ├── run-loop.sh              # 启动 long-running-loop
    └── monitor.sh               # 监控执行状态
```

---

## 参考项目

- [oh-my-codex](https://github.com/Yeachan-Heo/oh-my-codex) — ⭐2.8k，omx 主项目
- [codex-ralph](https://github.com/ammarshah1n/codex-ralph) — PRD 驱动自主实现
- [long-running-coding-loop](https://github.com/zalan159/long-running-coding-loop) — 验证：12小时跑完11个功能
- [codex-infinity](https://github.com/lee101/codex-infinity) — `--auto-next-steps` 无限续跑
- [openai/codex](https://github.com/openai/codex) — ⭐66k，Codex CLI 官方
