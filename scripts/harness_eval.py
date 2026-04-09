#!/usr/bin/env python3
"""
harness_eval.py — 自动化服务验证
受 OpenHarness-For-Codex 启发

功能：
  1. HTTP 探活（健康检查接口）
  2. 日志错误分析
  3. 测试命令执行
  4. 输出结构化评估报告 eval_report.json

用法：
  python3 harness_eval.py                    # 使用 eval_criteria.md 自动检测
  python3 harness_eval.py --url http://localhost:8000/health
  python3 harness_eval.py --test "pytest tests/"
  python3 harness_eval.py --log-file logs/service.log
  python3 harness_eval.py --all              # 执行全部检查

输出：
  .codex/harness/eval_report.json  — 结构化报告
  stdout                            — 人可读摘要
"""

import sys
import os
import json
import subprocess
import re
import time
import argparse
from datetime import datetime
from pathlib import Path
from urllib import request, error as urllib_error

EVAL_CRITERIA_FILE = Path("eval_criteria.md")
EVAL_REPORT_FILE   = Path(".codex/harness/eval_report.json")
LOG_FILE_DEFAULT   = Path("logs/service.log")

def now() -> str:
    return datetime.now().strftime("%Y-%m-%d %H:%M:%S")

def check_http(url: str, timeout: int = 10, retries: int = 3) -> dict:
    """HTTP 健康检查"""
    result = {"check": "http", "url": url, "passed": False, "status_code": None, "error": None, "response_ms": None}

    for attempt in range(retries):
        try:
            start = time.time()
            req = request.Request(url, headers={"User-Agent": "harness-eval/1.0"})
            with request.urlopen(req, timeout=timeout) as resp:
                elapsed = int((time.time() - start) * 1000)
                body = resp.read(512).decode("utf-8", errors="replace")
                result.update({
                    "passed": resp.status < 400,
                    "status_code": resp.status,
                    "response_ms": elapsed,
                    "body_preview": body[:200],
                })
                return result
        except urllib_error.HTTPError as e:
            result.update({"status_code": e.code, "error": str(e)})
        except Exception as e:
            result["error"] = str(e)
        if attempt < retries - 1:
            time.sleep(2)

    return result

def check_logs(log_file: Path, tail_lines: int = 100) -> dict:
    """日志错误分析"""
    result = {"check": "logs", "file": str(log_file), "passed": True, "errors": [], "warnings": []}

    if not log_file.exists():
        result.update({"passed": None, "error": f"日志文件不存在: {log_file}"})
        return result

    lines = []
    try:
        with open(log_file) as f:
            lines = f.readlines()[-tail_lines:]
    except Exception as e:
        result.update({"passed": False, "error": str(e)})
        return result

    error_patterns = [
        r"(?i)(traceback|error|exception|fatal|critical|panic|killed)",
        r"(?i)(segfault|out of memory|cannot allocate)",
        r"HTTP 5\d\d",
    ]
    warn_patterns = [
        r"(?i)(warning|warn|deprecated|timeout)",
    ]

    for line in lines:
        line = line.strip()
        for p in error_patterns:
            if re.search(p, line):
                result["errors"].append(line[:200])
                result["passed"] = False
                break
        else:
            for p in warn_patterns:
                if re.search(p, line):
                    result["warnings"].append(line[:200])
                    break

    # 去重
    result["errors"] = list(dict.fromkeys(result["errors"]))[:10]
    result["warnings"] = list(dict.fromkeys(result["warnings"]))[:10]
    return result

def check_tests(cmd: str, timeout: int = 300) -> dict:
    """运行测试命令"""
    result = {"check": "tests", "command": cmd, "passed": False, "exit_code": None, "output": "", "error": ""}

    try:
        proc = subprocess.run(
            cmd, shell=True, capture_output=True, text=True, timeout=timeout
        )
        passed = proc.returncode == 0
        result.update({
            "passed": passed,
            "exit_code": proc.returncode,
            "output": proc.stdout[-2000:] if proc.stdout else "",
            "error": proc.stderr[-1000:] if proc.stderr else "",
        })
    except subprocess.TimeoutExpired:
        result["error"] = f"超时（>{timeout}s）"
    except Exception as e:
        result["error"] = str(e)

    return result

def check_files(required_files: list) -> dict:
    """检查必要文件是否存在"""
    results = []
    all_passed = True
    for f in required_files:
        exists = Path(f).exists()
        if not exists:
            all_passed = False
        results.append({"file": f, "exists": exists})
    return {"check": "files", "passed": all_passed, "files": results}

def parse_eval_criteria(criteria_file: Path) -> dict:
    """从 eval_criteria.md 解析检查配置"""
    config = {"http_urls": [], "test_commands": [], "required_files": [], "log_file": None}

    if not criteria_file.exists():
        return config

    content = criteria_file.read_text()

    # 提取 HTTP 检查 URL
    for m in re.finditer(r"http[s]?://[^\s`'\">]+", content):
        url = m.group(0).rstrip(".,;)")
        if url not in config["http_urls"]:
            config["http_urls"].append(url)

    # 提取测试命令（代码块中的命令）
    for m in re.finditer(r"```(?:bash|sh)?\n(.*?)```", content, re.DOTALL):
        for line in m.group(1).splitlines():
            line = line.strip()
            if line and not line.startswith("#"):
                config["test_commands"].append(line)

    # 提取日志文件路径
    log_match = re.search(r"(?i)log[s]?[_\s]*file[:\s]+([^\n]+)", content)
    if log_match:
        config["log_file"] = log_match.group(1).strip()

    return config

def generate_report(checks: list) -> dict:
    """生成结构化评估报告"""
    all_passed = all(c.get("passed") is True for c in checks)
    critical_failures = [c for c in checks if c.get("passed") is False]

    return {
        "timestamp": now(),
        "overall_passed": all_passed,
        "total_checks": len(checks),
        "passed_checks": sum(1 for c in checks if c.get("passed") is True),
        "failed_checks": len(critical_failures),
        "checks": checks,
        "summary": "所有检查通过" if all_passed else f"{len(critical_failures)} 项检查失败",
        "critical_failures": [
            {"check": c["check"], "error": c.get("error") or str(c.get("errors", [])[:3])}
            for c in critical_failures
        ],
    }

def print_report(report: dict):
    """打印人可读报告"""
    icon = "✅" if report["overall_passed"] else "❌"
    print(f"\n{icon} 评估报告 — {report['timestamp']}")
    print(f"   总检查项：{report['total_checks']}  通过：{report['passed_checks']}  失败：{report['failed_checks']}")
    print()

    for c in report["checks"]:
        status = "✅" if c.get("passed") is True else ("⚠️" if c.get("passed") is None else "❌")
        print(f"  {status} [{c['check']}]", end="")

        if c["check"] == "http":
            print(f" {c.get('url')} → {c.get('status_code')} ({c.get('response_ms')}ms)")
        elif c["check"] == "tests":
            print(f" `{c.get('command')}` → exit {c.get('exit_code')}")
            if not c.get("passed") and c.get("output"):
                last_lines = c["output"].splitlines()[-5:]
                for line in last_lines:
                    print(f"      {line}")
        elif c["check"] == "logs":
            errs = len(c.get("errors", []))
            print(f" {c.get('file')} → {errs} 个错误")
            for err in c.get("errors", [])[:3]:
                print(f"      ⚠ {err[:100]}")
        elif c["check"] == "files":
            missing = [f["file"] for f in c.get("files", []) if not f["exists"]]
            if missing:
                print(f" 缺少文件: {', '.join(missing)}")
            else:
                print(f" 所有文件存在")
        else:
            print()

    print()
    if report["overall_passed"]:
        print("  结论：服务验证通过，可标记本轮任务为 done")
    else:
        print("  结论：验证失败，Agent 需分析以上错误并修复")

def main():
    parser = argparse.ArgumentParser(description="harness_eval — 自动化服务验证")
    parser.add_argument("--url", help="HTTP 健康检查 URL")
    parser.add_argument("--test", help="测试命令（如 pytest tests/）")
    parser.add_argument("--log-file", help="服务日志文件路径")
    parser.add_argument("--require-file", action="append", dest="required_files", default=[], help="必须存在的文件")
    parser.add_argument("--all", action="store_true", dest="run_all", help="执行全部检查")
    parser.add_argument("--criteria", default="eval_criteria.md", help="评估标准文件")
    parser.add_argument("--output", default=str(EVAL_REPORT_FILE), help="报告输出路径")
    args = parser.parse_args()

    checks = []

    # 从 eval_criteria.md 加载配置
    config = parse_eval_criteria(Path(args.criteria))

    # 确定要执行的检查
    urls          = [args.url] if args.url else (config["http_urls"] if args.run_all else [])
    test_cmds     = [args.test] if args.test else (config["test_commands"] if args.run_all else [])
    log_file      = Path(args.log_file) if args.log_file else (Path(config["log_file"]) if config["log_file"] else None)
    required_files = args.required_files

    # 如果什么参数都没给，尝试从 eval_criteria.md 加载
    if not urls and not test_cmds and not log_file and not required_files:
        print(f"ℹ  未指定检查项，从 {args.criteria} 加载...")
        urls      = config["http_urls"]
        test_cmds = config["test_commands"]
        if config["log_file"]:
            log_file = Path(config["log_file"])

    # HTTP 检查
    for url in urls:
        print(f"🌐 HTTP 检查: {url}")
        checks.append(check_http(url))

    # 测试命令
    for cmd in test_cmds:
        print(f"🧪 运行测试: {cmd}")
        checks.append(check_tests(cmd))

    # 日志分析
    if log_file:
        print(f"📋 分析日志: {log_file}")
        checks.append(check_logs(log_file))

    # 文件检查
    if required_files:
        print(f"📁 文件检查: {required_files}")
        checks.append(check_files(required_files))

    if not checks:
        print("⚠️  没有任何检查项。用法：python3 harness_eval.py --help")
        print("   或在 eval_criteria.md 中定义检查项后运行 --all")
        sys.exit(0)

    # 生成报告
    report = generate_report(checks)
    print_report(report)

    # 保存报告
    output_path = Path(args.output)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(json.dumps(report, indent=2, ensure_ascii=False))
    print(f"📄 报告已保存：{output_path}")

    sys.exit(0 if report["overall_passed"] else 1)

if __name__ == "__main__":
    main()
