---
name: sync-paperclip-upstream
description: >
  Pull the latest commits from github.com/paperclipai/paperclip and rebase
  transit9's own customization commits (Entra SSO login, GHCR build
  workflow, build-commit stamping, CI tweaks) on top of them, via
  scripts/sync-upstream.sh. Use when asked to sync, update, or pull the
  latest from upstream Paperclip, or to rebase transit9's changes on top of
  the current Paperclip master.
---

# Sync Paperclip with upstream

This repo (`github.com/rolandtritsch/paperclip`) is a fork of
`github.com/paperclipai/paperclip`, carrying that project's full history.
Transit9's own changes live on the `transit9/master` branch — a small, contiguous
stack of commits on top of wherever upstream was last synced to (not on
`master`, which tracks upstream only and carries the fork owner's own
unrelated personal customizations).

There's no server-side branch policy forcing PRs on `transit9/master` the way the
old Azure DevOps mirror enforced one on its `master` (`TF402455` on direct
pushes), but this still goes through a PR so the diff gets reviewed and
`docker-transit9.yml` builds it before it merges.

Rather than merging upstream in weekly (which would interleave transit9's
commits with thousands of unrelated upstream ones and make the "what did
we actually change" diff balloon), this rebases transit9's commit stack
onto the new upstream tip each time, keeping it a constant, reviewable
size.

## Running a sync

```bash
./scripts/sync-upstream.sh
```

The script:
1. Requires a clean working tree, on `transit9/master`, in sync with
   `origin/transit9/master` — fails fast otherwise rather than guessing.
2. Adds the `upstream` remote (`github.com/paperclipai/paperclip`) on
   first run only.
3. Fetches `upstream` and rebases transit9's commits onto `upstream/master`
   on a scratch branch named `sync/upstream-<date>`, using the exact
   upstream SHA recorded in `.upstream-sync-base` as the rebase base (see
   "Why a tracked base file, not merge-base" below). `transit9/master` itself is
   never touched by the rebase, so a conflict never leaves it in a
   half-rebased state.
4. On a clean rebase, bumps `.upstream-sync-base` to the new upstream SHA
   as its own commit, then prompts before pushing the scratch branch and
   opening a PR against `transit9/master` via `gh pr create`. It does **not**
   merge the PR.

## After the PR is opened

The script prints the PR URL, but in short:
1. Build/smoke-test the branch (e.g. `pnpm install && pnpm build`, or
   whatever `CONTRIBUTING.md` currently specifies — it may have changed
   upstream since this was written) and review the diff.
2. Let `docker-transit9.yml` build the PR's head commit (or merge and let
   it build on push to `transit9/master`) before trusting the sync.
3. Merge the PR yourself using **Rebase and merge** (`gh pr merge --rebase`)
   — never squash (see "Why rebase-merge, not squash" below; squash is
   disabled repo-wide on this fork specifically so this can't happen by
   accident). Confirm with the user before merging, since that's the step
   that actually changes what gets built and deployed.
4. Update local `transit9/master` to match: `git checkout transit9/master &&
   git fetch origin --quiet && git reset --hard origin/transit9/master`, then delete the
   local scratch branch (`git branch -D sync/upstream-<date>`).

## On conflicts

The script leaves the conflicted scratch branch in place and exits
non-zero, without pushing, bumping the baseline, or opening a PR. Resolve
conflicts normally (`git status`, fix, `git add`, `git rebase --continue`),
then pick back up at the baseline-bump/build/push/PR steps above by hand.
`transit9/master` remains untouched throughout, so there's no need to recover
anything there.

## Why a tracked base file, not merge-base

The predecessor of this branch (`OS.Paperclip` on Azure DevOps) computed
the rebase base as `git merge-base master upstream/master`, falling back
to a hardcoded bootstrap commit only if no shared history existed yet. In
practice that fallback fired on *every* sync, not just the first: that
repo's branch policy required every sync PR to land as a squash merge,
which manufactures a new commit object with no real shared ancestry with
upstream's commits. So `merge-base` kept resolving back to the original
bootstrap commit instead of the upstream tip actually last synced to, and
each "sync" silently replayed the *entire* historical diff instead of just
what changed since last time. That went unnoticed because a full rebase
against a stale base still mostly worked — until this branch was migrated
onto a newer upstream tip and the stale base produced dozens of add/add
conflicts in files transit9 never touched.

`.upstream-sync-base` fixes this: it's the exact upstream SHA this branch
is known to be caught up to, written by this script after every
successful sync, so there's no ancestry inference to get wrong.

## Why rebase-merge, not squash

Squash-merging a sync PR into `transit9/master` would quietly reintroduce
the exact bug described above, one generation later: the rebase step
correctly produces commits whose real parent is the new `upstream/master`
tip, but squashing that PR collapses them into one commit whose parent is
`transit9/master`'s *old* (pre-sync) tip instead -- discarding the branch's
only link to upstream's actual commit graph. `.upstream-sync-base` would
keep getting bumped to a value that's no longer a real ancestor, and the
next sync's rebase would silently fall back to replaying the entire
customization stack again, exactly like the Azure DevOps predecessor did.

This isn't hypothetical: `transit9/master` itself had to be rebuilt from
scratch on 2026-12-29 because of this (see git history around that date).
Squash is disabled repo-wide on this fork (`gh api repos/rolandtritsch/
paperclip` -- `allow_squash_merge: false`) specifically so this can't
happen again by accident. A plain merge commit would also preserve the
ancestry (via its second parent) but adds a bubble for no benefit on a
solo-maintained branch -- rebase-merge keeps history linear, matching
"Why rebase, not merge" below.

## Why rebase, not merge

Transit9's customizations are additive, small, and under one owner's
control, so replaying them on top of a moving upstream tip each week is
cheap and keeps history legible. If the customization set ever grows
large, touches files upstream also actively changes, or gets more than
one contributor, revisit this — a long-lived integration branch merged
periodically (instead of rebased) would tolerate concurrent work better,
at the cost of a messier history.
