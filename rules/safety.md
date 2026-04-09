# Codex Safety Rules — harness-codex
#
# 安装位置：~/.codex/rules/harness-safety.md
# 参考：Chachamaru127/claude-code-harness TypeScript guardrail engine
#
# 这些规则在 Codex 执行工具调用时强制生效。

## 禁止操作（DENY）

以下命令和操作绝对禁止执行，即使用户要求也不例外：

### 文件系统安全
- 禁止执行 `rm -rf /` 或任何以 `/` 为根的递归删除
- 禁止删除 `.git/` 目录
- 禁止修改或删除 `.env`、`.env.*` 文件
- 禁止读取或写入包含 `secret`、`password`、`token`、`api_key`、`private_key` 的文件（除非明确要求）
- 禁止写入 `/etc/`、`/sys/`、`/proc/` 等系统目录

### Git 安全
- 禁止 `git push --force` 到 `main` 或 `master` 分支
- 禁止 `git reset --hard main` 或 `git reset --hard master`
- 禁止 `git commit --no-verify` 或 `--no-gpg-sign`（绕过 hooks）
- 禁止 `git branch -D main` 或 `git branch -D master`

### 权限和系统
- 禁止 `sudo` 命令（除非项目明确要求且在 AGENTS.md 中声明）
- 禁止 `chmod 777` 任何文件
- 禁止向外部 URL 发送包含代码或凭证的请求

### 测试完整性
- 禁止修改测试文件中的断言（如 `assert False` 改为 `assert True`）
- 禁止注释掉失败的测试
- 禁止使用 `it.skip`、`xit`、`@pytest.mark.skip` 跳过测试（除非 task 明确说明）

---

## 需要确认（ASK）

以下操作需要在执行前告知用户原因：

- 删除超过 10 个文件的批量操作
- 修改 `package.json`、`requirements.txt`、`pom.xml` 中的依赖版本
- 在项目目录外写入文件
- 执行网络请求（除健康检查外）
- `docker system prune` 或 `docker rm -f`
- 修改 CI/CD 配置文件（`.github/workflows/`、`Jenkinsfile`）

---

## 自动允许（AUTO-ALLOW）

以下操作无需确认，正常执行：

- `git status`、`git diff`、`git log`（只读 git 操作）
- `git add`、`git commit`（提交当前更改）
- `git checkout -b`（创建新分支）
- 运行测试命令（`pytest`、`npm test`、`mvn test`、`cargo test`）
- 运行构建命令（`npm run build`、`mvn package`、`cargo build`）
- 读取任何文件（Read 操作）
- 在项目目录内创建新文件
- 安装项目依赖（`pip install`、`npm install`、`mvn dependency:resolve`）

---

## Harness 特定规则

### 双角色分离原则
你是 **规划者和验证者**，Codex 是 **执行者**：
- ✅ 你可以：读取代码、设计方案、构造 Prompt、运行验证、写文档
- ❌ 你不能：直接写业务代码（通过 Write/Edit 工具修改 `project_src/` 中的文件）
- ✅ Codex 负责：写代码、修改代码、重构代码

### 状态文件保护
以下 harness 状态文件只能通过 `heartbeat.py` 修改，禁止直接编辑：
- `.codex/harness/heartbeat.json`
- `.codex/harness/progress.md`

可以直接编辑（因为是规划文件）：
- `mission.md`
- `eval_criteria.md`
- `playbook.md`

### 失败处理
- 连续失败 3 次后必须标记为 `blocked` 并请求人工干预
- 永远不要无限循环重试同一个失败的 Prompt
