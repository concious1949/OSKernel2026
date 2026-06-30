# PLAN - Final Archive

Updated 2026-06-30 CST.

This project is complete for the initial contest submission window. `main` is
the final branch.

## Final State

- Final branch: `main`
- Highest-scoring judged kernel commit: `31db3800a5bc45446f5b7483195590b73a996a54`
- Score tag: `oj-1849-clone-burnerquar`
- Recorded OJ score: `1849.97`

`main` is a documentation-only descendant of `31db380`: commits after the judged
kernel add compliance files, status documents, and evidence packets. They do not
change `kernel/` or `Makefile`.

## Final Materials

- Project book / design summary: `docs/PROJECT_BOOK.md`
- Source license: `LICENSE`
- Third-party attribution: `NOTICE.md`
- Documentation license: `docs/DOCUMENTATION_LICENSE.md`
- AI usage disclosure: `docs/AI_USAGE.md`
- Score history: `docs/oj-scores.csv`
- Final readiness note: `OJ-READY.md`

## Score History

The active score record is `docs/oj-scores.csv`. The final line is:

```text
2026-06-28,31db380,1849.97,FINAL main candidate: clone-abi fix 08acf0e plus structural LTP burner quarantine 31db380; tag oj-1849-clone-burnerquar; +306 over old main floor 1543.76.
```

Older review packets that mention `1508` are historical evidence from earlier
milestones and should not be read as the current status.

## What Changed After The Judged Kernel

Documentation-only commits:

- `3e46efa docs: add final contest compliance materials`
- `4ec7a07 docs: clarify judged kernel commit`
- later status cleanup commits, if any

These commits intentionally make GitLab `main` more submission-complete while
preserving the exact highest-scoring kernel tree.
