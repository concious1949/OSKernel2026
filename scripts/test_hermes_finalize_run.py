#!/usr/bin/env python3
import json
import pathlib
import subprocess
import tempfile
import textwrap
import unittest


REPO_ROOT = pathlib.Path(__file__).resolve().parents[1]
FINALIZER = REPO_ROOT / "scripts" / "hermes_finalize_run.py"


def write_fixture(root: pathlib.Path, status: str = "0") -> None:
    (root / ".hermes" / "status").mkdir(parents=True)
    (root / "review_packets").mkdir()
    (root / "TASK_QUEUE.md").write_text(
        textwrap.dedent(
            """\
            # Task Queue

            ### TASK-008: vendor deps

            Status: pending

            Acceptance:
            - offline build works.

            ### TASK-009: root make all

            Status: pending
            """
        ),
        encoding="utf-8",
    )
    (root / "AGENT_LOG.md").write_text(
        textwrap.dedent(
            """\
            # Agent Log

            ## Log
            """
        ),
        encoding="utf-8",
    )
    (root / "HANDOFF.md").write_text(
        textwrap.dedent(
            """\
            # Handoff

            Last updated: 2026-06-08 23:36 Asia/Shanghai

            ## Current Goal

            Next goal is TASK-008.
            """
        ),
        encoding="utf-8",
    )
    status_data = {
        "lastUpdated": "2026-06-09 10:00:00 CST",
        "runId": "TASK-008-20260609-100000",
        "task": "TASK-008",
        "status": status,
        "localLog": "/repo/.hermes/runs/TASK-008-20260609-100000/codex.log",
        "remoteLog": "/home/lenovo/oskernel2025-x/.hermes/runs/TASK-008-20260609-100000/codex.log",
        "packet": "/repo/.hermes/outbox/TASK-008-20260609-100000.md",
        "logTail": "PASS: metadata offline\nPASS: rv build offline\nPASS: la build offline",
    }
    (root / ".hermes" / "status" / "current.json").write_text(
        json.dumps(status_data),
        encoding="utf-8",
    )


class HermesFinalizeRunTest(unittest.TestCase):
    def run_finalizer(self, root: pathlib.Path) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["/usr/bin/python3", str(FINALIZER), str(root), "TASK-008-20260609-100000"],
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=False,
        )

    def test_completed_run_updates_queue_log_and_handoff_idempotently(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            write_fixture(root, status="0")

            first = self.run_finalizer(root)
            second = self.run_finalizer(root)

            self.assertEqual(first.returncode, 0, first.stderr)
            self.assertEqual(second.returncode, 0, second.stderr)

            task_queue = (root / "TASK_QUEUE.md").read_text(encoding="utf-8")
            self.assertIn("Status: completed", task_queue)
            self.assertIn("Hermes run: `TASK-008-20260609-100000`", task_queue)
            self.assertIn("Status: pending", task_queue)
            self.assertEqual(task_queue.count("HERMES-AUTO-RESULT:START"), 1)

            agent_log = (root / "AGENT_LOG.md").read_text(encoding="utf-8")
            self.assertEqual(agent_log.count("TASK-008-20260609-100000"), 1)

            handoff = (root / "HANDOFF.md").read_text(encoding="utf-8")
            self.assertIn("## Hermes Automation Latest", handoff)
            self.assertIn("Next task: `TASK-009`", handoff)
            self.assertIn("Last run: `TASK-008-20260609-100000`", handoff)
            self.assertEqual(list((root / "review_packets").iterdir()), [])

    def test_blocked_run_marks_blocked_and_writes_review_packet(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            write_fixture(root, status="7")

            result = self.run_finalizer(root)

            self.assertEqual(result.returncode, 0, result.stderr)
            task_queue = (root / "TASK_QUEUE.md").read_text(encoding="utf-8")
            self.assertIn("Status: blocked", task_queue)

            handoff = (root / "HANDOFF.md").read_text(encoding="utf-8")
            self.assertIn("Next task: blocked on `TASK-008`", handoff)

            packets = list((root / "review_packets").glob("*TASK-008*hermes-blocker.md"))
            self.assertEqual(len(packets), 1)
            self.assertIn("PASS: rv build offline", packets[0].read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
