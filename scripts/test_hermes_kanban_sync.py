#!/usr/bin/env python3
import json
import pathlib
import sqlite3
import subprocess
import tempfile
import textwrap
import unittest


REPO_ROOT = pathlib.Path(__file__).resolve().parents[1]
SYNC = REPO_ROOT / "scripts" / "hermes_kanban_sync.py"


def create_db(path: pathlib.Path) -> None:
    conn = sqlite3.connect(path)
    try:
        conn.executescript(
            """
            CREATE TABLE tasks (
                id TEXT PRIMARY KEY,
                title TEXT NOT NULL,
                body TEXT,
                assignee TEXT,
                status TEXT NOT NULL,
                priority INTEGER DEFAULT 0,
                created_by TEXT,
                created_at INTEGER NOT NULL,
                started_at INTEGER,
                completed_at INTEGER,
                workspace_kind TEXT NOT NULL DEFAULT 'scratch',
                workspace_path TEXT,
                branch_name TEXT,
                claim_lock TEXT,
                claim_expires INTEGER,
                tenant TEXT,
                result TEXT,
                idempotency_key TEXT,
                consecutive_failures INTEGER NOT NULL DEFAULT 0,
                worker_pid INTEGER,
                last_failure_error TEXT,
                max_runtime_seconds INTEGER,
                last_heartbeat_at INTEGER,
                current_run_id INTEGER,
                workflow_template_id TEXT,
                current_step_key TEXT,
                skills TEXT,
                model_override TEXT,
                max_retries INTEGER,
                goal_mode INTEGER NOT NULL DEFAULT 0,
                goal_max_turns INTEGER,
                session_id TEXT
            );
            CREATE TABLE task_runs (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                task_id TEXT NOT NULL,
                profile TEXT,
                step_key TEXT,
                status TEXT NOT NULL,
                claim_lock TEXT,
                claim_expires INTEGER,
                worker_pid INTEGER,
                max_runtime_seconds INTEGER,
                last_heartbeat_at INTEGER,
                started_at INTEGER NOT NULL,
                ended_at INTEGER,
                outcome TEXT,
                summary TEXT,
                metadata TEXT,
                error TEXT
            );
            CREATE TABLE task_events (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                task_id TEXT NOT NULL,
                run_id INTEGER,
                kind TEXT NOT NULL,
                payload TEXT,
                created_at INTEGER NOT NULL
            );
            """
        )
        conn.commit()
    finally:
        conn.close()


def write_fixture(root: pathlib.Path) -> pathlib.Path:
    (root / ".hermes" / "status").mkdir(parents=True)
    (root / "TASK_QUEUE.md").write_text(
        textwrap.dedent(
            """\
            # Queue

            ### TASK-023: Fix the executor freeze

            Status: pending

            Acceptance:
            - no freeze.

            ### TASK-024: Fix glibc loader

            Status: pending

            Acceptance:
            - glibc works.
            """
        ),
        encoding="utf-8",
    )
    status = {
        "runId": "TASK-023-20260611-185622",
        "task": "TASK-023",
        "status": "running",
        "packet": "/repo/.hermes/outbox/TASK-023-20260611-185622.md",
        "localLog": "/repo/.hermes/runs/TASK-023-20260611-185622/codex.log",
        "remoteLog": "/home/lenovo/oskernel2025-x/.hermes/runs/TASK-023-20260611-185622/codex.log",
        "remoteState": {
            "pid": "130518",
            "processAlive": True,
            "exitStatusPresent": False,
        },
        "logTail": "RUN LTP CASE block_dev\nHARNESS STALL",
    }
    status_path = root / ".hermes" / "status" / "current.json"
    status_path.write_text(json.dumps(status), encoding="utf-8")
    return status_path


class HermesKanbanSyncTest(unittest.TestCase):
    def test_syncs_stable_task_cards_and_active_run_context(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            status_path = write_fixture(root)
            db_path = root / "kanban.db"
            create_db(db_path)

            result = subprocess.run(
                ["/usr/bin/python3", str(SYNC), str(status_path), str(db_path), str(root)],
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                check=False,
            )

            self.assertEqual(result.returncode, 0, result.stderr)
            conn = sqlite3.connect(db_path)
            try:
                rows = conn.execute(
                    "select id, title, status, body from tasks order by id"
                ).fetchall()
            finally:
                conn.close()

            ids = [row[0] for row in rows]
            self.assertIn("oskernel-TASK-023", ids)
            self.assertIn("oskernel-TASK-024", ids)
            self.assertNotIn("oskernel-TASK-023-20260611-185622", ids)

            active = next(row for row in rows if row[0] == "oskernel-TASK-023")
            self.assertEqual(active[2], "running")
            self.assertIn("Run: TASK-023-20260611-185622", active[3])
            self.assertIn("RUN LTP CASE block_dev", active[3])

            pending = next(row for row in rows if row[0] == "oskernel-TASK-024")
            self.assertEqual(pending[2], "todo")

    def test_archives_historical_cards_before_active_queue(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            status_path = write_fixture(root)
            db_path = root / "kanban.db"
            create_db(db_path)
            conn = sqlite3.connect(db_path)
            try:
                now = 1
                conn.execute(
                    "insert into tasks (id,title,status,created_at,workspace_kind) values (?,?,?,?,?)",
                    ("oskernel-TASK-014", "TASK-014 old blocked", "blocked", now, "existing"),
                )
                conn.execute(
                    "insert into tasks (id,title,status,created_at,workspace_kind) values (?,?,?,?,?)",
                    ("oskernel-TASK-008-20260609-001415", "TASK-008 old run", "blocked", now, "existing"),
                )
                conn.commit()
            finally:
                conn.close()

            result = subprocess.run(
                ["/usr/bin/python3", str(SYNC), str(status_path), str(db_path), str(root)],
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                check=False,
            )

            self.assertEqual(result.returncode, 0, result.stderr)
            conn = sqlite3.connect(db_path)
            try:
                rows = dict(conn.execute("select id, status from tasks").fetchall())
            finally:
                conn.close()

            self.assertEqual(rows["oskernel-TASK-014"], "done")
            self.assertEqual(rows["oskernel-TASK-008-20260609-001415"], "done")


if __name__ == "__main__":
    unittest.main()
