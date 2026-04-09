#!/usr/bin/env python3
"""
heartbeat.py — 跨 session 状态机
受 OpenHarness-For-Codex 启发

用法：
  python3 heartbeat.py init              # 初始化 heartbeat.md
  python3 heartbeat.py status            # 查看当前状态
  python3 heartbeat.py start <task>      # 开始任务
  python3 heartbeat.py done <task>       # 完成任务
  python3 heartbeat.py fail <task> <msg> # 标记失败
  python3 heartbeat.py next              # 推进到下一个任务
  python3 heartbeat.py blocked <msg>     # 标记为阻塞
  python3 heartbeat.py complete          # 全部完成
  python3 heartbeat.py context           # 输出给 Agent 读取的上下文摘要

状态流转：
  idle → in_progress → done → next(idle)
                     → failed(重试) → blocked
"""

import sys
import json
import re
from datetime import datetime
from pathlib import Path

HEARTBEAT_FILE = Path(".codex/harness/heartbeat.json")
PROGRESS_FILE  = Path(".codex/harness/progress.md")

VALID_STATES = {"idle", "in_progress", "done", "failed", "blocked", "complete"}

def now() -> str:
    return datetime.now().strftime("%Y-%m-%d %H:%M:%S")

def load() -> dict:
    if not HEARTBEAT_FILE.exists():
        return {}
    return json.loads(HEARTBEAT_FILE.read_text())

def save(state: dict):
    HEARTBEAT_FILE.parent.mkdir(parents=True, exist_ok=True)
    HEARTBEAT_FILE.write_text(json.dumps(state, indent=2, ensure_ascii=False))

def log_progress(msg: str):
    PROGRESS_FILE.parent.mkdir(parents=True, exist_ok=True)
    with open(PROGRESS_FILE, "a") as f:
        f.write(f"[{now()}] {msg}\n")

def cmd_init(args):
    """初始化 heartbeat 状态"""
    state = {
        "status": "idle",
        "current_task": None,
        "iteration": 0,
        "consecutive_failures": 0,
        "max_failures": 3,
        "started_at": now(),
        "updated_at": now(),
        "tasks_completed": [],
        "tasks_failed": [],
        "last_error": None,
        "mission_file": "mission.md",
        "eval_criteria_file": "eval_criteria.md",
    }
    save(state)
    log_progress("INIT: heartbeat 初始化")
    print(f"✓ heartbeat 初始化完成：{HEARTBEAT_FILE}")

def cmd_status(args):
    """查看当前状态"""
    state = load()
    if not state:
        print("❌ heartbeat 未初始化，请先运行：python3 heartbeat.py init")
        sys.exit(1)

    status = state.get("status", "unknown")
    task   = state.get("current_task", "无")
    iter_n = state.get("iteration", 0)
    fails  = state.get("consecutive_failures", 0)
    icons  = {"idle": "⏳", "in_progress": "🔄", "done": "✅", "failed": "❌", "blocked": "🚫", "complete": "🎉"}

    print(f"""
┌─────────────────────────────────────────┐
│  Harness 状态                           │
├─────────────────────────────────────────┤
│  状态：{icons.get(status, '?')} {status:<32}│
│  任务：{task:<35}│
│  轮次：{iter_n:<35}│
│  连续失败：{fails:<31}│
│  更新：{state.get('updated_at', 'N/A'):<33}│
├─────────────────────────────────────────┤
│  已完成：{', '.join(state.get('tasks_completed', [])) or '无':<31}│
│  失败：  {', '.join(state.get('tasks_failed', [])) or '无':<31}│
└─────────────────────────────────────────┘""")

    if state.get("last_error"):
        print(f"  最后错误：{state['last_error']}")

def cmd_start(args):
    """开始一个任务"""
    if not args:
        print("用法：python3 heartbeat.py start <task_name>")
        sys.exit(1)
    task = " ".join(args)
    state = load()
    if not state:
        print("❌ 请先初始化：python3 heartbeat.py init")
        sys.exit(1)

    state["status"] = "in_progress"
    state["current_task"] = task
    state["iteration"] += 1
    state["updated_at"] = now()
    save(state)
    log_progress(f"START [迭代{state['iteration']}]: {task}")
    print(f"🔄 开始任务（迭代 {state['iteration']}）：{task}")

def cmd_done(args):
    """完成当前任务"""
    task = " ".join(args) if args else None
    state = load()
    current = task or state.get("current_task", "unknown")

    state["status"] = "done"
    state["consecutive_failures"] = 0
    state["last_error"] = None
    state["updated_at"] = now()
    if current and current not in state.get("tasks_completed", []):
        state.setdefault("tasks_completed", []).append(current)
    save(state)
    log_progress(f"DONE: {current}")
    print(f"✅ 任务完成：{current}")

def cmd_fail(args):
    """标记失败"""
    msg = " ".join(args) if args else "未知错误"
    state = load()

    state["consecutive_failures"] = state.get("consecutive_failures", 0) + 1
    state["last_error"] = msg
    state["updated_at"] = now()

    max_fails = state.get("max_failures", 3)
    if state["consecutive_failures"] >= max_fails:
        state["status"] = "blocked"
        save(state)
        log_progress(f"BLOCKED（达到最大失败次数 {max_fails}）: {msg}")
        print(f"🚫 已阻塞（连续失败 {state['consecutive_failures']} 次）：{msg}")
        print(f"   手动修复后执行：python3 heartbeat.py next 恢复")
    else:
        state["status"] = "failed"
        save(state)
        log_progress(f"FAIL（{state['consecutive_failures']}/{max_fails}）: {msg}")
        print(f"❌ 任务失败（{state['consecutive_failures']}/{max_fails}）：{msg}")

def cmd_next(args):
    """推进到下一个任务（重置为 idle）"""
    state = load()
    state["status"] = "idle"
    state["current_task"] = None
    state["consecutive_failures"] = 0
    state["last_error"] = None
    state["updated_at"] = now()
    save(state)
    log_progress("NEXT: 进入下一任务")
    print("⏭  准备好进行下一个任务（状态: idle）")

def cmd_blocked(args):
    """手动标记为阻塞"""
    msg = " ".join(args) if args else "需要人工干预"
    state = load()
    state["status"] = "blocked"
    state["last_error"] = msg
    state["updated_at"] = now()
    save(state)
    log_progress(f"BLOCKED（手动）: {msg}")
    print(f"🚫 标记为阻塞：{msg}")
    print("   解决后执行：python3 heartbeat.py next")

def cmd_complete(args):
    """标记全部完成"""
    state = load()
    state["status"] = "complete"
    state["current_task"] = None
    state["updated_at"] = now()
    state["completed_at"] = now()
    save(state)
    log_progress("COMPLETE: 所有任务完成 🎉")
    print("🎉 Mission Complete！")

def cmd_context(args):
    """输出给 Agent 读取的上下文摘要（用于 session 恢复）"""
    state = load()
    if not state:
        print("heartbeat 未初始化")
        return

    status = state.get("status", "unknown")
    task   = state.get("current_task") or "无"
    iter_n = state.get("iteration", 0)
    fails  = state.get("consecutive_failures", 0)
    err    = state.get("last_error") or "无"
    done   = state.get("tasks_completed", [])

    # 给 Agent 的恢复指令
    print(f"""=== HARNESS CONTEXT（Agent 恢复上下文）===
当前状态: {status}
当前任务: {task}
执行轮次: {iter_n}
连续失败: {fails}
最后错误: {err}
已完成任务: {', '.join(done) if done else '无'}
更新时间: {state.get('updated_at', 'N/A')}

=== 恢复指令 ===
""")

    if status == "idle":
        print("→ 状态为 idle，读取 mission.md 和 eval_criteria.md，开始下一个任务")
    elif status == "in_progress":
        print(f"→ 上次会话中断，任务 [{task}] 未完成，继续执行")
    elif status == "done":
        print(f"→ 任务 [{task}] 已完成，调用：python3 heartbeat.py next，然后开始下一任务")
    elif status == "failed":
        print(f"→ 任务失败（{fails}次），分析错误：{err}")
        print("→ 尝试修复后调用：python3 heartbeat.py start <task_name>")
    elif status == "blocked":
        print(f"→ 任务已阻塞，需要人工干预：{err}")
        print("→ 修复后调用：python3 heartbeat.py next")
    elif status == "complete":
        print("→ 所有任务已完成！检查 deliverables/ 目录")

COMMANDS = {
    "init":     cmd_init,
    "status":   cmd_status,
    "start":    cmd_start,
    "done":     cmd_done,
    "fail":     cmd_fail,
    "next":     cmd_next,
    "blocked":  cmd_blocked,
    "complete": cmd_complete,
    "context":  cmd_context,
}

if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] not in COMMANDS:
        print(f"用法：python3 heartbeat.py [{' | '.join(COMMANDS.keys())}] [args...]")
        sys.exit(1)

    cmd  = sys.argv[1]
    args = sys.argv[2:]
    COMMANDS[cmd](args)
