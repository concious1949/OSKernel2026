#!/usr/bin/env python3
import json
import sqlite3
import sys
import time


def main() -> int:
    status_path, db_path, root = sys.argv[1:4]
    with open(status_path, "r", encoding="utf-8") as f:
        data = json.load(f)

    run_id = data.get("runId") or "unknown"
    task = data.get("task") or "TASK"
    raw_status = data.get("status") or "running"
    now = int(time.time())

    if raw_status == "running":
        task_status = "in_progress"
        run_status = "running"
        completed_at = None
    elif raw_status == "0":
        task_status = "done"
        run_status = "completed"
        completed_at = now
    else:
        task_status = "blocked"
        run_status = "failed"
        completed_at = None

    task_id = f"oskernel-{run_id}"
    title = f"{task}: remote Codex execution"
    body = "\n".join(
        [
            "Project: oskernel2025-x",
            f"Run: {run_id}",
            f"Packet: {data.get('packet') or ''}",
            f"Local log: {data.get('localLog') or ''}",
            f"Remote log: {data.get('remoteLog') or ''}",
            "",
            "Agent flow:",
            "- Local Codex creates packet",
            "- Hermes transfers and dispatches",
            "- Remote WSL Codex executes",
            "- Hermes collects logs/results",
        ]
    )
    metadata = json.dumps(
        {
            "source": "oskernel-hermes-automation",
            "runId": run_id,
            "packet": data.get("packet"),
            "localLog": data.get("localLog"),
            "remoteLog": data.get("remoteLog"),
            "flow": data.get("flow", []),
        },
        ensure_ascii=False,
    )
    summary = (data.get("logTail") or "")[-2000:]

    conn = sqlite3.connect(db_path, timeout=10)
    try:
        cur = conn.cursor()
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
              result=excluded.result,
              last_heartbeat_at=excluded.last_heartbeat_at
            """,
            (
                task_id,
                title,
                body,
                "Remote WSL Codex",
                task_status,
                1,
                "Hermes automation",
                now,
                now,
                completed_at,
                "existing",
                root,
                None,
                summary if raw_status != "running" else None,
                task_id,
                now,
            ),
        )
        cur.execute(
            "select id from task_runs where task_id = ? order by id desc limit 1",
            (task_id,),
        )
        row = cur.fetchone()
        if row:
            run_db_id = row[0]
            cur.execute(
                """
                update task_runs set
                  status=?,
                  ended_at=?,
                  outcome=?,
                  summary=?,
                  metadata=?,
                  last_heartbeat_at=?
                where id=?
                """,
                (
                    run_status,
                    completed_at,
                    raw_status,
                    summary,
                    metadata,
                    now,
                    run_db_id,
                ),
            )
        else:
            cur.execute(
                """
                insert into task_runs (
                  task_id, profile, step_key, status, worker_pid, started_at,
                  ended_at, outcome, summary, metadata, last_heartbeat_at
                )
                values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    task_id,
                    "oskernel-remote-codex",
                    task,
                    run_status,
                    None,
                    now,
                    completed_at,
                    raw_status,
                    summary,
                    metadata,
                    now,
                ),
            )
            run_db_id = cur.lastrowid

        cur.execute("update tasks set current_run_id=? where id=?", (run_db_id, task_id))
        cur.execute(
            """
            insert into task_events (task_id, run_id, kind, payload, created_at)
            values (?, ?, ?, ?, ?)
            """,
            (
                task_id,
                run_db_id,
                "heartbeat" if raw_status == "running" else "completed",
                metadata,
                now,
            ),
        )
        conn.commit()
    finally:
        conn.close()

    print(task_id)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
