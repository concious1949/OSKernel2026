# Git Workflow

Updated 2026-08-11 after moving Git authority to sirgroup.

## Authority and Remote

All source edits and Git operations happen in:

```text
/data/users/yxzhang/projects/oskernel-final-2026
```

The worktree uses external metadata:

```text
/data/users/yxzhang/.local/share/gitdirs/oskernel-final-2026.git
```

Remote:

```text
origin https://gitlab.eduxiji.net/T2026104229910571/oskernel2025-x.git
```

Never print or embed credentials in commands, logs, remotes, or documents.
Mac's push URL is disabled; its source copy is a One Way Safe backup only.

## Branch Policy

- `main`: immutable currently judged candidate unless promotion is explicitly
  authorized.
- `dev/*`: normal development and frequent checkpoint pushes.
- No force push, history rewrite, or automatic OJ submission.
- One coherent change per commit; do not mix raw logs or generated artifacts.

The current development branch starts at submitted C11 commit `c3c8c4da`:

```text
dev/post-c11-20260811
```

## Normal Development Loop

Before editing:

```sh
pwd
git status --short --branch
git fetch origin
git log -1 --oneline --decorate
```

After a focused red/green result:

```sh
git diff --check
git diff --stat
git status --short
git add -- <explicit-source-test-doc-paths>
git diff --cached --check
git diff --cached --name-status
```

Commit messages must state the behavioral change, verification limits, and AI
assistance when applicable. Push the current development branch explicitly:

```sh
git push -u origin HEAD
```

Commit and push still require the authorization defined in `AGENTS.md`.

## What Must Not Be Staged

- `2026OSImage-Pub/`, `.local/`, images, QEMU logs, and container archives;
- `target/`, build directories, object files, generated kernels, and raw dumps;
- `review_packets/**/runs` and `review_packets/**/snapshot` raw artifacts;
- generated `vendor/**/liblwext4-*.a` files;
- unrelated existing untracked files or another experiment's evidence.

Use explicit pathspecs. Do not use `git add -A` in this worktree.

## Local Index Exceptions

The sirgroup index marks tracked historical `.codex-logs`, absent editor
settings, and two build-generated lwext4 archives as `skip-worktree`. Audit the
complete local list before integrating a remote change:

```sh
git ls-files -v | rg '^S '
```

To intentionally update one of those paths:

```sh
git update-index --no-skip-worktree -- <path>
```

Do not clear all skip bits globally.

## Promoting a Candidate to Main

Promotion requires explicit user authorization after the applicable gates:

1. Fetch and verify the current `origin/main` SHA.
2. Export the candidate index and reproduce its source manifest.
3. Run offline dual-architecture production build and required regressions.
4. Verify `origin/main` is an ancestor of the candidate.
5. Review the exact staged/committed path list and disclosure text.
6. Dry-run an ordinary push, then push without `--force`.
7. Read back `refs/heads/main` with `git ls-remote` and compare full SHAs.

OJ submission is a separate human-authorized action tied to that read-back SHA.

## Recovery Rules

- If `origin/main` moved, fetch and inspect the graph; do not push over it.
- If a source conflict appears, stop and preserve both versions before choosing.
- If credentials fail, inspect the configured username without printing tokens.
- Never use `git reset --hard`, broad `git clean`, or force push to repair a
  mixed worktree.
- The separate `/data/users/yxzhang/oskernel2025-x` clone is bootstrap/fallback
  only and is not a development or build path.
