#!/usr/bin/env python3
from __future__ import annotations

import json
import pathlib
import re
import sys
from datetime import datetime


START = "<!-- HERMES-AUTO-RESULT:START -->"
END = "<!-- HERMES-AUTO-RESULT:END -->"


def read_text(path: pathlib.Path) -> str:
    return path.read_text(encoding="utf-8", errors="replace")


def write_text(path: pathlib.Path, text: str) -> None:
    path.write_text(text, encoding="utf-8")


def task_from_run_id(run_id: str) -> str:
    match = re.match(r"^(TASK-\d+)", run_id)
    if not match:
        raise ValueError(f"cannot infer task id from run id: {run_id}")
    return match.group(1)


def final_status(raw_status: str) -> str:
    if raw_status == "0":
        return "completed"
    if raw_status == "running":
        return "in_progress"
    return "blocked"


def concise_summary(log_tail: str) -> str:
    lines = [line.strip() for line in log_tail.splitlines() if line.strip()]
    interesting = [
        line
        for line in lines
        if re.search(r"\b(PASS|FAIL|blocked|Blocker|error|offline|build|commit|push)\b", line, re.I)
    ]
    picked = interesting[-5:] if interesting else lines[-5:]
    summary = "; ".join(picked)
    return summary[:700] if summary else "No log tail captured."


def load_status(root: pathlib.Path, run_id: str) -> dict:
    status_path = root / ".hermes" / "status" / "current.json"
    if not status_path.exists():
        raise FileNotFoundError(f"status file not found: {status_path}")
    data = json.loads(read_text(status_path))
    if data.get("runId") != run_id:
        raise ValueError(f"status runId {data.get('runId')!r} does not match {run_id!r}")
    return data


def split_task_sections(text: str) -> list[tuple[int, int, str]]:
    matches = list(re.finditer(r"(?m)^### (TASK-\d+):.*$", text))
    sections = []
    for index, match in enumerate(matches):
        end = matches[index + 1].start() if index + 1 < len(matches) else len(text)
        sections.append((match.start(), end, match.group(1)))
    return sections


def replace_auto_block(section: str, block: str) -> str:
    pattern = re.compile(
        rf"\n?{re.escape(START)}.*?{re.escape(END)}\n?",
        re.S,
    )
    if pattern.search(section):
        section = pattern.sub("\n" + block.rstrip() + "\n", section)
    else:
        section = section.rstrip() + "\n\n" + block.rstrip() + "\n"
    return section


def update_task_queue(root: pathlib.Path, data: dict, status_label: str, summary: str) -> str:
    path = root / "TASK_QUEUE.md"
    text = read_text(path)
    task = data["task"]
    sections = split_task_sections(text)
    target = next((section for section in sections if section[2] == task), None)
    if target is None:
        raise ValueError(f"{task} section not found in {path}")

    start, end, _ = target
    section = text[start:end]
    if re.search(r"(?m)^Status:\s*.*$", section):
        section = re.sub(r"(?m)^Status:\s*.*$", f"Status: {status_label}", section, count=1)
    else:
        section = section.rstrip() + f"\n\nStatus: {status_label}\n"

    block = "\n".join(
        [
            START,
            "Result:",
            f"- Hermes run: `{data['runId']}`",
            f"- Status: {status_label}",
            f"- Local log: `{data.get('localLog', '')}`",
            f"- Remote log: `{data.get('remoteLog', '')}`",
            f"- Summary: {summary}",
            END,
        ]
    )
    section = replace_auto_block(section, block)
    write_text(path, text[:start] + section + text[end:])
    return task


def append_agent_log(root: pathlib.Path, data: dict, status_label: str, summary: str) -> None:
    path = root / "AGENT_LOG.md"
    text = read_text(path)
    run_id = data["runId"]
    if run_id in text:
        return

    entry = "\n".join(
        [
            "",
            data.get("lastUpdated") or datetime.now().strftime("%Y-%m-%d %H:%M:%S %Z"),
            "Agent: Hermes/Codex",
            f"Task: {data['task']}",
            "Actions: Dispatched remote WSL Codex through Hermes and finalized the run state automatically.",
            f"Commands: `scripts/hermes-run-task.sh {data['task']}`; run `{run_id}`.",
            f"Result: {status_label}. {summary}",
            "AI usage note: Remote WSL Codex executed the task; local Codex coordinated dispatch, collection, dashboard sync, and workflow finalization.",
            "Commit: pending",
            "",
        ]
    )
    write_text(path, text.rstrip() + "\n" + entry)


def pending_tasks(task_queue: str) -> list[tuple[str, str]]:
    tasks = []
    for start, end, task in split_task_sections(task_queue):
        section = task_queue[start:end]
        status_match = re.search(r"(?m)^Status:\s*(\S+)", section)
        if not status_match or status_match.group(1) != "pending":
            continue
        title = section.splitlines()[0].replace(f"### {task}:", "", 1).strip()
        tasks.append((task, title))
    return tasks


def replace_handoff_section(text: str, section: str) -> str:
    pattern = re.compile(r"(?ms)^## Hermes Automation Latest\n.*?(?=^## |\Z)")
    if pattern.search(text):
        return pattern.sub(section.rstrip() + "\n\n", text)

    current_goal = re.search(r"(?m)^## Current Goal$", text)
    if current_goal:
        return text[: current_goal.start()] + section.rstrip() + "\n\n" + text[current_goal.start() :]
    return text.rstrip() + "\n\n" + section.rstrip() + "\n"


def update_handoff(root: pathlib.Path, data: dict, status_label: str, summary: str) -> None:
    path = root / "HANDOFF.md"
    text = read_text(path)
    task_queue = read_text(root / "TASK_QUEUE.md")
    if status_label == "completed":
        pending = pending_tasks(task_queue)
        next_line = f"Next task: `{pending[0][0]}` {pending[0][1]}." if pending else "Next task: none pending."
    elif status_label == "in_progress":
        next_line = f"Next task: `{data['task']}` is still in progress."
    else:
        next_line = f"Next task: blocked on `{data['task']}`; inspect the review packet before continuing."

    section = "\n".join(
        [
            "## Hermes Automation Latest",
            f"Last updated: {data.get('lastUpdated', '')}",
            f"- Last run: `{data['runId']}`",
            f"- Status: {status_label}",
            f"- {next_line}",
            f"- Local log: `{data.get('localLog', '')}`",
            f"- Remote log: `{data.get('remoteLog', '')}`",
            f"- Summary: {summary}",
        ]
    )
    write_text(path, replace_handoff_section(text, section))


def write_review_packet(root: pathlib.Path, data: dict, summary: str) -> pathlib.Path | None:
    if final_status(str(data.get("status", ""))) != "blocked":
        return None

    date = datetime.now().strftime("%Y-%m-%d")
    task = data["task"]
    run_id = data["runId"]
    path = root / "review_packets" / f"{date}-{task}-{run_id}-hermes-blocker.md"
    if path.exists() and run_id in read_text(path):
        return path

    body = "\n".join(
        [
            f"# {task} Hermes Blocker",
            "",
            f"- Run: `{run_id}`",
            f"- Raw status: `{data.get('status', '')}`",
            f"- Local log: `{data.get('localLog', '')}`",
            f"- Remote log: `{data.get('remoteLog', '')}`",
            f"- Summary: {summary}",
            "",
            "## Log Tail",
            "",
            "```text",
            str(data.get("logTail", "")),
            "```",
            "",
        ]
    )
    write_text(path, body)
    return path


def main(argv: list[str]) -> int:
    if len(argv) != 3:
        print(f"usage: {argv[0]} ROOT_DIR RUN_ID", file=sys.stderr)
        return 2

    root = pathlib.Path(argv[1]).resolve()
    run_id = argv[2]
    data = load_status(root, run_id)
    data.setdefault("task", task_from_run_id(run_id))
    status_label = final_status(str(data.get("status", "")))
    summary = concise_summary(str(data.get("logTail", "")))

    update_task_queue(root, data, status_label, summary)
    append_agent_log(root, data, status_label, summary)
    update_handoff(root, data, status_label, summary)
    packet = write_review_packet(root, data, summary)

    print(f"finalized {run_id}: {status_label}")
    if packet:
        print(f"review packet: {packet}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
