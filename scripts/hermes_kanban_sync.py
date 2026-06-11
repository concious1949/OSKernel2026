#!/usr/bin/env python3
from __future__ import annotations
import json
import re
import sqlite3
import sys
import time
import os
from pathlib import Path


TASK_RE = re.compile(r"^### (TASK-\d+):\s*(.*)$")
ACTIVE_QUEUE_START = os.environ.get("HERMES_KANBAN_ACTIVE_QUEUE_START", "TASK-023")
STATUS_MAP = {
    "pending": "todo",
    "todo": "todo",
    "ready": "ready",
    "scheduled": "scheduled",
    "review": "review",
    "in_progress": "running",
    "running": "running",
    "blocked": "blocked",
    "failed": "blocked",
    "completed": "done",
    "done": "done",
}


def read_status(status_path: Path) -> dict:
    with status_path.open("r", encoding="utf-8") as f:
        return json.load(f)


def parse_queue(root: Path) -> list[dict]:
    queue_path = root / "TASK_QUEUE.md"
    if not queue_path.exists():
        return []
    tasks: list[dict] = []
    current: dict | None = None
    body: list[str] = []
    for line in queue_path.read_text(encoding="utf-8").splitlines():
        match = TASK_RE.match(line)
        if match:
            if current is not None:
                current["body"] = "\n".join(body).strip()
                tasks.append(current)
            current = {"task": match.group(1), "title": match.group(2).strip(), "status": "pending"}
            body = [line]
            continue
        if current is None:
            continue
        body.append(line)
        if line.startswith("Status:"):
            parts = line.split(None, 1)
            if len(parts) == 2:
                current["status"] = parts[1].strip()
    if current is not None:
        current["body"] = "\n".join(body).strip()
        tasks.append(current)
    return tasks


def kanban_status(queue_status: str, active_task: str, task: str, raw_run_status: str) -> str:
    if task == active_task and raw_run_status == "running":
        return "running"
    if task == active_task and raw_run_status == "0":
        return "done"
    if task == active_task and raw_run_status not in ("", "running", "0"):
        return "blocked"
    return STATUS_MAP.get(queue_status, "todo")


def build_task_body(task: dict, status_data: dict, is_active: bool) -> tuple[str, str | None]:
    lines = [
        f"Project: oskernel2025-x",
        f"Task: {task['task']}",
        f"Queue status: {task.get('status', 'pending')}",
    ]
    result = None
    if is_active:
        remote_state = status_data.get("remoteState") or {}
        lines += [
            "",
            "Active Hermes run:",
            f"- Run: {status_data.get('runId') or ''}",
            f"- Raw status: {status_data.get('status') or ''}",
            f"- Remote pid: {remote_state.get('pid') or ''}",
            f"- Process alive: {remote_state.get('processAlive')}",
            f"- Exit status present: {remote_state.get('exitStatusPresent')}",
            f"- Packet: {status_data.get('packet') or ''}",
            f"- Local log: {status_data.get('localLog') or ''}",
            f"- Remote log: {status_data.get('remoteLog') or ''}",
        ]
        tail = (status_data.get("logTail") or "").strip()
        if tail:
            lines += ["", "Latest tail:", tail[-2000:]]
            result = tail[-2000:]
    lines += ["", "Queue card:", task.get("body") or ""]
    return "\n".join(lines), result


def upsert_task(cur: sqlite3.Cursor, *, task_id: str, title: str, body: str, status: str,
                root: str, now: int, result: str | None, current_run_id: int | None) -> None:
    completed_at = now if status == "done" else None
    started_at = now if status == "running" else None
    cur.execute(
        """
        insert into tasks (
          id, title, body, assignee, status, priority, created_by,
          created_at, started_at, completed_at, workspace_kind,
          workspace_path, current_run_id, result, idempotency_key,
          last_heartbeat_at
        )
        values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        on conflict(id) do update set
          title=excluded.title,
          body=excluded.body,
          assignee=excluded.assignee,
          status=excluded.status,
          started_at=coalesce(tasks.started_at, excluded.started_at),
          completed_at=excluded.completed_at,
          workspace_path=excluded.workspace_path,
          current_run_id=excluded.current_run_id,
          result=excluded.result,
          last_heartbeat_at=excluded.last_heartbeat_at
        """,
        (
            task_id,
            title,
            body,
            "Remote WSL Codex" if status == "running" else "Local/Hermes",
            status,
            1,
            "Hermes automation",
            now,
            started_at,
            completed_at,
            "existing",
            root,
            current_run_id,
            result,
            task_id,
            now,
        ),
    )


def upsert_active_run(cur: sqlite3.Cursor, *, task_id: str, status_data: dict, now: int) -> int | None:
    run_id = status_data.get("runId") or ""
    if not run_id:
        return None
    raw_status = status_data.get("status") or "running"
    if raw_status == "running":
        run_status = "running"
        ended_at = None
        outcome = None
    elif raw_status == "0":
        run_status = "done"
        ended_at = now
        outcome = "completed"
    else:
        run_status = "blocked"
        ended_at = now
        outcome = raw_status
    metadata = json.dumps(
        {
            "source": "oskernel-hermes-automation",
            "runId": run_id,
            "packet": status_data.get("packet"),
            "localLog": status_data.get("localLog"),
            "remoteLog": status_data.get("remoteLog"),
            "remoteState": status_data.get("remoteState"),
        },
        ensure_ascii=False,
    )
    summary = (status_data.get("logTail") or "")[-2000:]
    cur.execute(
        "select id from task_runs where task_id=? and step_key=? order by id desc limit 1",
        (task_id, run_id),
    )
    row = cur.fetchone()
    if row:
        run_db_id = row[0]
        cur.execute(
            """
            update task_runs set status=?, ended_at=?, outcome=?, summary=?,
              metadata=?, last_heartbeat_at=? where id=?
            """,
            (run_status, ended_at, outcome, summary, metadata, now, run_db_id),
        )
    else:
        cur.execute(
            """
            insert into task_runs (
              task_id, profile, step_key, status, worker_pid, started_at,
              ended_at, outcome, summary, metadata, last_heartbeat_at
            ) values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                task_id,
                "oskernel-remote-codex",
                run_id,
                run_status,
                None,
                now,
                ended_at,
                outcome,
                summary,
                metadata,
                now,
            ),
        )
        run_db_id = cur.lastrowid
    cur.execute(
        "insert into task_events (task_id, run_id, kind, payload, created_at) values (?, ?, ?, ?, ?)",
        (task_id, run_db_id, "heartbeat" if run_status == "running" else "completed", metadata, now),
    )
    return run_db_id


def mark_old_run_cards_done(cur: sqlite3.Cursor, now: int) -> None:
    cur.execute(
        """
        update tasks
           set status='done', completed_at=coalesce(completed_at, ?), last_heartbeat_at=?
         where id glob 'oskernel-TASK-[0-9][0-9][0-9]-*'
           and status!='done'
        """,
        (now, now),
    )
    cur.execute(
        """
        update task_runs
           set status='done', ended_at=coalesce(ended_at, ?), outcome=coalesce(outcome, 'historical-run-card-closed'), last_heartbeat_at=?
         where task_id glob 'oskernel-TASK-[0-9][0-9][0-9]-*'
           and status!='done'
        """,
        (now, now),
    )


def archive_historical_queue_cards(cur: sqlite3.Cursor, now: int) -> None:
    cur.execute(
        """
        update tasks
           set status='done', completed_at=coalesce(completed_at, ?), last_heartbeat_at=?
         where id glob 'oskernel-TASK-[0-9][0-9][0-9]'
           and id < ?
           and status!='done'
        """,
        (now, now, f"oskernel-{ACTIVE_QUEUE_START}"),
    )


def main() -> int:
    status_path, db_path, root = sys.argv[1:4]
    root_path = Path(root)
    status_data = read_status(Path(status_path))
    queue_tasks = parse_queue(root_path)
    active_task = status_data.get("task") or ""
    raw_run_status = status_data.get("status") or ""
    now = int(time.time())

    conn = sqlite3.connect(db_path, timeout=10)
    try:
        cur = conn.cursor()
        mark_old_run_cards_done(cur, now)
        archive_historical_queue_cards(cur, now)
        active_run_db_id: int | None = None
        if active_task:
            active_run_db_id = upsert_active_run(
                cur,
                task_id=f"oskernel-{active_task}",
                status_data=status_data,
                now=now,
            )
        for task in queue_tasks:
            if task["task"] < ACTIVE_QUEUE_START:
                continue
            stable_id = f"oskernel-{task['task']}"
            is_active = task["task"] == active_task
            status = kanban_status(task.get("status", "pending"), active_task, task["task"], raw_run_status)
            body, result = build_task_body(task, status_data, is_active)
            upsert_task(
                cur,
                task_id=stable_id,
                title=f"{task['task']}: {task['title']}",
                body=body,
                status=status,
                root=root,
                now=now,
                result=result,
                current_run_id=active_run_db_id if is_active else None,
            )
        conn.commit()
    finally:
        conn.close()

    print(f"oskernel-{active_task}" if active_task else "oskernel-queue")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
