#!/usr/bin/env bash
set -euo pipefail

# Rebases transit9's own customization commits (Entra SSO login, GHCR build
# workflow, build-commit stamping, CI tweaks) on top of the latest
# github.com/paperclipai/paperclip master, without dragging that project's
# own ~9,300-commit history into a merge each time.
#
# `transit9/master` is a regular branch on this fork (github.com/rolandtritsch/
# paperclip) -- there's no server-side policy forcing PRs here, but this
# still goes through one so the diff gets reviewed before it ships an image.
#
# Usage:
#   ./scripts/sync-upstream.sh
#
# First run only: adds a git remote named `upstream` pointing at
# https://github.com/paperclipai/paperclip.git.
#
# Requires: `gh` CLI logged in (`gh auth status`).

cd "$(dirname "${BASH_SOURCE[0]}")/.."

# Deliberately NOT `git merge-base transit9/master upstream/master`: every prior
# sync on the Azure DevOps predecessor of this branch was squash-merged
# (its branch policy required it), which manufactures a new commit object
# with no shared ancestry with upstream's real commits. That silently
# broke merge-base on every sync after the first -- it kept resolving back
# to the original bootstrap commit instead of the upstream tip actually
# last synced to, so each "sync" replayed the full historical diff instead
# of just the commits since last time. Confirmed the hard way migrating
# this branch onto a newer upstream tip (see git history around the
# transit9/master branch's creation).
#
# This file is the fix: it's the exact upstream/master SHA this branch is
# known to be caught up to, updated by this script after every successful
# sync -- no ancestry inference needed.
BASE_FILE=".upstream-sync-base"

if [ -n "$(git status --porcelain)" ]; then
  echo "error: working tree is not clean -- commit, stash, or discard changes first" >&2
  exit 1
fi

current_branch="$(git rev-parse --abbrev-ref HEAD)"
if [ "$current_branch" != "transit9/master" ]; then
  echo "error: expected to be on transit9/master, currently on '$current_branch'" >&2
  exit 1
fi

git fetch origin --quiet
if [ "$(git rev-parse transit9/master)" != "$(git rev-parse origin/transit9/master)" ]; then
  echo "error: local transit9/master is not in sync with origin/transit9/master -- pull first" >&2
  exit 1
fi

if [ ! -f "$BASE_FILE" ]; then
  echo "error: $BASE_FILE is missing -- this branch has no recorded sync baseline" >&2
  exit 1
fi
base="$(tr -d '[:space:]' < "$BASE_FILE")"

if ! git remote get-url upstream >/dev/null 2>&1; then
  echo "Adding upstream remote (github.com/paperclipai/paperclip)"
  git remote add upstream https://github.com/paperclipai/paperclip.git
fi

echo "Fetching upstream..."
git fetch upstream --quiet

new_upstream="$(git rev-parse upstream/master)"
if [ "$base" = "$new_upstream" ]; then
  echo "Already up to date with upstream/master ($base) -- nothing to do."
  exit 0
fi

scratch_branch="sync/upstream-$(date +%Y-%m-%d)"
if git rev-parse --verify --quiet "$scratch_branch" >/dev/null; then
  echo "error: branch $scratch_branch already exists -- delete it or try again tomorrow" >&2
  exit 1
fi

echo "Replaying $(git rev-list --count "$base"..transit9/master) transit9 commit(s) onto upstream/master..."
git checkout -b "$scratch_branch" transit9/master --quiet
if ! git rebase --onto upstream/master "$base" "$scratch_branch"; then
  echo
  echo "Rebase stopped with conflicts on '$scratch_branch'. transit9/master is untouched." >&2
  echo "Resolve conflicts, 'git add' the fixed files, then 'git rebase --continue'." >&2
  echo "Once the rebase finishes cleanly, re-run this script's remaining steps by hand:" >&2
  echo "  pnpm install && pnpm build   # or whatever CONTRIBUTING.md currently specifies" >&2
  echo "  echo ${new_upstream} > ${BASE_FILE} && git add ${BASE_FILE}" >&2
  echo "  git commit --amend --no-edit   # fold the baseline bump into the last replayed commit" >&2
  echo "  git push -u origin $scratch_branch" >&2
  echo "  gh pr create --title \"Sync with upstream paperclip ($(date +%Y-%m-%d))\" \\" >&2
  echo "    --base transit9/master --head $scratch_branch" >&2
  exit 1
fi

# Record the new baseline as its own commit on the scratch branch, so the
# PR diff shows exactly what moved: this one-line bump plus the replayed
# commits above it.
echo "$new_upstream" > "$BASE_FILE"
git add "$BASE_FILE"
git commit -m "Bump upstream sync baseline to $(git rev-parse --short "$new_upstream")" --quiet

echo
echo "Rebase complete on '$scratch_branch'. Replayed commits:"
git log --oneline "upstream/master..$scratch_branch"

echo
echo "Build/smoke-test before pushing, e.g.: pnpm install && pnpm build"
read -r -p "Push '$scratch_branch' and open a PR against transit9/master now? [y/N] " confirm
if [ "$confirm" != "y" ] && [ "$confirm" != "Y" ]; then
  echo "Stopping. Push and open the PR yourself when ready:"
  echo "  git push -u origin $scratch_branch"
  echo "  gh pr create --title \"Sync with upstream paperclip ($(date +%Y-%m-%d))\" \\"
  echo "    --base transit9/master --head $scratch_branch"
  exit 0
fi

git push -u origin "$scratch_branch"
pr_url="$(gh pr create \
  --title "Sync with upstream paperclip ($(date +%Y-%m-%d))" \
  --body "Rebases transit9's customization commits onto upstream/master ($(git rev-parse --short "$new_upstream")). See scripts/sync-upstream.sh / .claude/skills/sync-paperclip-upstream." \
  --base transit9/master --head "$scratch_branch")"

echo
echo "Opened $pr_url"
echo "Review the build (docker-transit9.yml also runs on this branch's pushes once merged),"
echo "then merge it yourself -- this script never merges a PR."
echo
echo "After it merges, update your local transit9/master:"
echo "  git checkout transit9/master && git fetch origin --quiet && git reset --hard origin/transit9/master"
echo "  git branch -D $scratch_branch"
