#!/usr/bin/env bash
set -euo pipefail

# Rebases transit9's own customization commits (Entra SSO login, ACR build
# pipeline, build-commit stamping, CI tweaks -- currently 17 commits) on top
# of the latest github.com/paperclipai/paperclip master, without dragging
# that project's own ~9,300-commit history into a merge each time.
#
# Does NOT push. It leaves the result on a scratch branch
# (sync/upstream-<date>) and prints the exact push command, so you can
# build/smoke-test first and push to `master` (a force-push, since this
# rewrites history) only once you're happy with it.
#
# Usage:
#   ./scripts/sync-upstream.sh
#
# First run only: adds a git remote named `upstream` pointing at
# https://github.com/paperclipai/paperclip.git.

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
  echo "Once the rebase finishes cleanly, re-run this script's build/push steps by hand:" >&2
  echo "  pnpm install && pnpm build   # or whatever CONTRIBUTING.md currently specifies" >&2
  echo "  git push --force-with-lease origin $scratch_branch:master" >&2
  exit 1
fi

echo
echo "Rebase complete on '$scratch_branch'. Replayed commits:"
git log --oneline "upstream/master..$scratch_branch"
echo
echo "Next steps (not automated by this script):"
echo "  1. Build/smoke-test, e.g.: pnpm install && pnpm build"
echo "  2. Review the diff, then push:"
echo "       git push --force-with-lease origin $scratch_branch:master"
echo "  3. Update your local master: git checkout master && git reset --hard $scratch_branch"
echo "  4. Delete the scratch branch: git branch -D $scratch_branch"
