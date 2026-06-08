# Codex Rules

Codex is the executor. It may notice problems, but it should not silently expand
scope or make strategic decisions.

## Task Discipline

1. Execute exactly one task from `TASK_QUEUE.md`.
2. Stay within the allowed files.
3. Add or run mechanical checks whenever possible.
4. Do not perform unrelated refactors.
5. Do not delete, weaken, or bypass tests.
6. Do not create fake successful outputs.
7. Commit only after acceptance, and only when the task asks for it or the user
   approves.

## Mandatory Escalation

Stop and request Hermes/Claude review when:

1. The task requires changing architecture or baseline.
2. The same test fails twice and the cause is unclear.
3. The fix requires files outside the task's allowed list.
4. `TASK_QUEUE.md` conflicts with `ACCEPTANCE_CRITERIA.md`.
5. A proposed change would delete, weaken, skip, or fake a test.
6. Contest rules or test point interpretation is uncertain.
7. The task affects more than three modules.
8. A baseline attribution or license question appears.

## Return Format

```text
TASK_ID:
STATUS: completed | blocked | failed
FILES_CHANGED:
COMMANDS_RUN:
TEST_RESULT:
SUMMARY:
RISKS:
ESCALATION_NEEDED:
NEXT:
```

