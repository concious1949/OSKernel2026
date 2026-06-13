Local boundary review rejected the previous TASK-023 run as not accepted.

Context:
- Previous run: `TASK-023-20260611-164603`
- Previous commit in WSL: `f520256b624928367e8ce07d23a810a08b269584`
- Review packet: `review_packets/2026-06-11-TASK-023-watchdog-budget-profile.md`
- The implementation work is useful, but TASK-023 acceptance is still blocked.

Acceptance gaps that must be resolved before any later task may run:
1. The exact 5657cca/OJ LTP wedging case was not identified. The review packet
   says the available local rich images do not contain `ltp/testcases/bin`.
2. Full OJ-shaped profile-A multi-group runs on BOTH architectures were not
   completed end-to-end. The packet only records bounded partial rich-image
   runs.

Your mission for this follow-up:
- Continue from the current WSL worktree/commit. Do not reset or revert prior
  TASK-023 work.
- First exhaustively search only local/remote workspace artifacts for a true
  LTP-containing rootfs/image/payload: `.m0-baselines`, `.hermes`, downloads
  already present on WSL, `contest_capture`, copied judge outputs, and any
  documented local image paths. Do not rely on network access.
- If a real LTP payload is found, run the missing TASK-023 acceptance work:
  identify the wedging case/order with evidence, complete OJ-shaped profile-A
  runs on both architectures, update the review packet with measured group
  seconds, and commit the result.
- If no real LTP payload exists, do not fake acceptance. Update TASK_QUEUE.md
  and HANDOFF.md to mark TASK-023 blocked on the missing LTP-containing judge
  image/rootfs, add a short review packet or append to the existing packet with
  the exact artifact search locations and negative evidence, commit that
  workflow-state/blocker update, and return blocked.
- Do not start TASK-024 or any later task.
- Do not submit to OJ.
- Do not tail or supervise unrelated Hermes runs.

Return the normal Hermes packet fields plus:
- Whether a real LTP payload was found.
- Exact paths searched.
- If accepted: exact LTP wedging case and full-run evidence.
- If blocked: the precise missing artifact and what the user must provide.
