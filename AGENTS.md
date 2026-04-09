# AGENTS.md — harness-codex 项目上下文

> 这个文件在 codex/omx 于本目录运行时自动加载，告诉 agent 它在做什么。

## 项目定位

这是一个 **Codex CLI 自主编码 harness 工具集**，用于实现：
1. 需求头脑风暴（$deep-interview）
2. 技术方案规划（$ralplan）
3. 无人值守自主执行（$ralph / codex-ralph）

## 目录结构

```
harness-codex/
├── README.md                  # 完整工作流文档
├── setup.sh                   # 一键安装脚本
├── AGENTS.md                  # 本文件
├── templates/
│   ├── PRD.md.example         # PRD 模板（codex-ralph 使用）
│   ├── tasks.json.example     # 任务模板（long-running-loop 使用）
│   └── app_spec.txt.example   # 规格模板（nonstop-agent 使用）
└── scripts/
    ├── start-session.sh       # 启动 omx 交互会话
    ├── run-ralph.sh           # 启动 codex-ralph 自主循环
    ├── run-loop.sh            # 启动 long-running-coding-loop
    └── monitor.sh             # 监控运行状态
```

## 当前环境

- **Codex CLI**：`@openai/codex@0.118.0`（via nvm，Node 22）
- **后端**：octopus 本机代理（http://23.95.170.17:38898/v1）
- **模型**：`gpt-5.3-codex`（在 ~/.codex/config.toml 中配置）
- **注意**：所有调用 `codex` CLI 的工具均自动继承此配置，无需设置 OPENAI_API_KEY

## 核心原则

- 先写 PRD / 需求文档，再启动自主执行
- 每个故事/任务完成后自动 git commit，保证进度可追溯
- 中断可恢复：所有工具均支持从上次中断处续跑
