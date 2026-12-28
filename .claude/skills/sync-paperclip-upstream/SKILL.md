---
name: sync-paperclip-upstream
description: >
  Pull the latest commits from github.com/paperclipai/paperclip and rebase
  transit9's own customization commits (Entra SSO login, ACR build pipeline,
  build-commit stamping, CI tweaks) on top of them, via scripts/sync-upstream.sh.
  Use when asked to sync, update, or pull the latest from upstream Paperclip,
  or to rebase transit9's changes on top of the current Paperclip master.
---

# Sync Paperclip with upstream

This repo (`transit9.visualstudio.com/.../OS/_git/paperclip`) is a
near-complete mirror of the upstream project at
`github.com/paperclipai/paperclip` — it carries that project's full
history and thousands of its own internal branches. Transit9's own
changes are a small, contiguous stack of commits sitting at the tip of
`master` (currently 17: Entra ID SSO login, the Azure Pipeline + ACR
build/push, build-commit stamping on the login/settings pages, and a
couple of CI tweaks).

Rather than merging upstream in weekly (which would interleave
transit9's commits with thousands of unrelated upstream ones and make
the "what did we actually change" diff balloon), this rebases transit9's
commit stack onto the new upstream tip each time, keeping it a constant,
reviewable size.

## Running a sync

```bash
./scripts/sync-upstream.sh
```

The script:
1. Requires a clean working tree, on `master`, in sync with
   `origin/master` — fails fast otherwise rather than guessing.
2. Adds the `upstream` remote (`github.com/paperclipai/paperclip`) on
   first run only.
3. Fetches `upstream`, finds the correct rebase base
   (`git merge-base master upstream/master` — falls back to the known
   bootstrap commit `f4b6297572` only if no shared history exists yet,
   which should only matter on the very first run ever), and rebases
   transit9's commits onto `upstream/master` on a scratch branch named
   `sync/upstream-<date>`. `master` itself is never touched by the
   rebase, so a conflict never leaves it in a half-rebased state.
4. Stops and prints next steps — it never pushes on its own.

## After a clean rebase

The script prints the exact commands, but in short:
1. Build/smoke-test the result on the scratch branch (e.g. `pnpm install
   && pnpm build`, or whatever `CONTRIBUTING.md` currently specifies —
   it may have changed upstream since this was written).
2. Push it to `master`. This is a **force-push** (the rebase rewrites
   history) — `master` has no ADO branch policies blocking this, but
   confirm with the user before pushing, same as any other force-push:
   `git push --force-with-lease origin sync/upstream-<date>:master`.
3. Fast-forward local `master` to match (`git checkout master && git
   reset --hard sync/upstream-<date>`), then delete the scratch branch.

## On conflicts

The script leaves the conflicted scratch branch in place and exits
non-zero. Resolve conflicts normally (`git status`, fix, `git add`,
`git rebase --continue`), then pick back up at the build/push steps
above. `master` remains untouched throughout, so there's no need to
recover anything there.

## Why rebase, not merge

Transit9's customizations are additive, small, and under one owner's
control, so replaying them on top of a moving upstream tip each week is
cheap and keeps history legible. If the customization set ever grows
large, touches files upstream also actively changes, or gets more than
one contributor, revisit this — a long-lived integration branch merged
periodically (instead of rebased) would tolerate concurrent work better,
at the cost of a messier history.
