#!/usr/bin/env bash
set -euo pipefail

# Rebases transit9's own customization commits (Entra SSO login, ACR build
# pipeline, build-commit stamping, CI tweaks -- currently 18 commits) on top
# of the latest github.com/paperclipai/paperclip master, without dragging
# that project's own ~9,300-commit history into a merge each time.
#
# `master` has a branch policy requiring PRs (direct pushes, including
# force-pushes, are rejected with TF402455), so this pushes the rebased
# result to a scratch branch (sync/upstream-<date>) and opens a PR against
# master via `az repos pr create` -- it does NOT complete/merge the PR.
# Build/smoke-test and review the diff, then complete it yourself (squash
# merge is required by a branch policy on master; see the printed command).
#
# Usage:
#   ./scripts/sync-upstream.sh
#
# First run only: adds a git remote named `upstream` pointing at
# https://github.com/paperclipai/paperclip.git.
#
# Requires: az CLI logged in, with
#   az devops configure --defaults organization=https://dev.azure.com/transit9

cd "$(dirname "${BASH_SOURCE[0]}")/.."

# The last pure-upstream commit before transit9's first customization commit
# (dab7673027, "Merged PR 460: Add Microsoft Entra ID SSO as a login
# option"). Only used to bootstrap the very first sync, before `master`
# shares any fetched history with `upstream` -- every sync after that
# derives the base itself via `git merge-base`.
BOOTSTRAP_BASE="f4b6297572"

if [ -n "$(git status --porcelain)" ]; then
  echo "error: working tree is not clean -- commit, stash, or discard changes first" >&2
  exit 1
fi

current_branch="$(git rev-parse --abbrev-ref HEAD)"
if [ "$current_branch" != "master" ]; then
  echo "error: expected to be on master, currently on '$current_branch'" >&2
  exit 1
fi

git fetch origin --quiet
if [ "$(git rev-parse master)" != "$(git rev-parse origin/master)" ]; then
  echo "error: local master is not in sync with origin/master -- pull first" >&2
  exit 1
fi

if ! git remote get-url upstream >/dev/null 2>&1; then
  echo "Adding upstream remote (github.com/paperclipai/paperclip)"
  git remote add upstream https://github.com/paperclipai/paperclip.git
fi

echo "Fetching upstream..."
git fetch upstream --quiet

base="$(git merge-base master upstream/master || true)"
if [ -z "$base" ]; then
  echo "No shared history with upstream yet -- using bootstrap base $BOOTSTRAP_BASE"
  base="$BOOTSTRAP_BASE"
fi

if [ "$base" = "$(git rev-parse upstream/master)" ]; then
  echo "Already up to date with upstream/master ($base) -- nothing to do."
  exit 0
fi

scratch_branch="sync/upstream-$(date +%Y-%m-%d)"
if git rev-parse --verify --quiet "$scratch_branch" >/dev/null; then
  echo "error: branch $scratch_branch already exists -- delete it or try again tomorrow" >&2
  exit 1
fi

echo "Replaying $(git rev-list --count "$base"..master) transit9 commit(s) onto upstream/master..."
git checkout -b "$scratch_branch" master --quiet
if ! git rebase --onto upstream/master "$base" "$scratch_branch"; then
  echo
  echo "Rebase stopped with conflicts on '$scratch_branch'. master is untouched." >&2
  echo "Resolve conflicts, 'git add' the fixed files, then 'git rebase --continue'." >&2
  echo "Once the rebase finishes cleanly, re-run this script's remaining steps by hand:" >&2
  echo "  pnpm install && pnpm build   # or whatever CONTRIBUTING.md currently specifies" >&2
  echo "  git push -u origin $scratch_branch" >&2
  echo "  az repos pr create --title \"Sync with upstream paperclip ($(date +%Y-%m-%d))\" \\" >&2
  echo "    --source-branch $scratch_branch --target-branch master --project OS --repository paperclip" >&2
  exit 1
fi

echo
echo "Rebase complete on '$scratch_branch'. Replayed commits:"
git log --oneline "upstream/master..$scratch_branch"

echo
echo "Build/smoke-test before pushing, e.g.: pnpm install && pnpm build"
read -r -p "Push '$scratch_branch' and open a PR against master now? [y/N] " confirm
if [ "$confirm" != "y" ] && [ "$confirm" != "Y" ]; then
  echo "Stopping. Push and open the PR yourself when ready:"
  echo "  git push -u origin $scratch_branch"
  echo "  az repos pr create --title \"Sync with upstream paperclip ($(date +%Y-%m-%d))\" \\"
  echo "    --source-branch $scratch_branch --target-branch master --project OS --repository paperclip"
  exit 0
fi

git push -u origin "$scratch_branch"
pr_id="$(az repos pr create \
  --title "Sync with upstream paperclip ($(date +%Y-%m-%d))" \
  --description "Rebases transit9's customization commits onto upstream/master ($(git rev-parse --short upstream/master)). See scripts/sync-upstream.sh / .claude/skills/sync-paperclip-upstream." \
  --source-branch "$scratch_branch" --target-branch master \
  --project OS --repository paperclip \
  --query pullRequestId -o tsv)"

echo
echo "Opened PR #$pr_id."
echo "master requires squash-merge PRs (branch policy) -- once reviewed/built, complete it with:"
echo "  az repos pr update --id $pr_id --status completed --squash true --delete-source-branch true"
echo
echo "After it completes, update your local master:"
echo "  git checkout master && git fetch origin --quiet && git reset --hard origin/master"
echo "  git branch -D $scratch_branch"
