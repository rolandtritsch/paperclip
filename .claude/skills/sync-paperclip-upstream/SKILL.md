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
`master` (currently 18: Entra ID SSO login, the Azure Pipeline + ACR
build/push, build-commit stamping on the login/settings pages, a couple
of CI tweaks, and this sync tooling itself).

`master` has a branch policy requiring PRs — direct pushes (including
force-pushes) are rejected with `TF402455`, and only squash merges are
allowed. See [[create-pr]] in the transit9 workspace skills for the
general pattern this follows.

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
4. On a clean rebase, prompts before pushing the scratch branch and
   opening a PR against `master` via `az repos pr create` (requires
   `az devops configure --defaults
   organization=https://dev.azure.com/transit9` to already be set up —
   see [[az-access]]). It does **not** complete/merge the PR.

## After the PR is opened

The script prints the PR number and the completion command, but in
short:
1. Build/smoke-test the branch (e.g. `pnpm install && pnpm build`, or
   whatever `CONTRIBUTING.md` currently specifies — it may have changed
   upstream since this was written) and review the diff.
2. Complete the PR with a squash merge (required by `master`'s branch
   policy) and delete the source branch:
   `az repos pr update --id <id> --status completed --squash true
   --delete-source-branch true`. Confirm with the user before
   completing — merging into `master` is the step that actually changes
   what gets deployed.
3. Update local `master` to match: `git checkout master && git fetch
   origin --quiet && git reset --hard origin/master`, then delete the
   local scratch branch (`git branch -D sync/upstream-<date>`).

## On conflicts

The script leaves the conflicted scratch branch in place and exits
non-zero, without pushing or opening a PR. Resolve conflicts normally
(`git status`, fix, `git add`, `git rebase --continue`), then pick back
up at the build/push/PR steps above by hand. `master` remains untouched
throughout, so there's no need to recover anything there.

## Why rebase, not merge

Transit9's customizations are additive, small, and under one owner's
control, so replaying them on top of a moving upstream tip each week is
cheap and keeps history legible. If the customization set ever grows
large, touches files upstream also actively changes, or gets more than
one contributor, revisit this — a long-lived integration branch merged
periodically (instead of rebased) would tolerate concurrent work better,
at the cost of a messier history.
