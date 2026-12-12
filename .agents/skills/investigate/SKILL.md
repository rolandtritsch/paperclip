---
name: investigate
description: Research a Paperclip symptom, question, or suspected bug before committing to a fix. Reads the owning code, searches paperclipai/paperclip issues and PRs for prior reports and resolutions, and searches the wider web for community discussion. Produces a grounded diagnosis report, not a repair; hand off to fix-failed-paperclip-run when a fix is wanted.
---

# Investigate

Answer "what is actually going on" with evidence from three independent sources —
the code, this repository's public issue/PR history, and discussion outside
GitHub — before anyone commits to a fix. The deliverable is a diagnosis report.
It may recommend a fix, a known workaround, an upgrade, or filing a new issue,
but it does not itself change production code. When the user wants the fix
implemented and shipped, hand off to `fix-failed-paperclip-run` after this
investigation, carrying the evidence forward instead of re-deriving it.

Use this skill for an open-ended "why does X happen" / "look into Y" / "has
anyone hit this before" request. Use `fix-failed-paperclip-run` directly
instead when the request already names a specific failed run and wants it
fixed — do not insert a redundant investigation phase in that case.

## 1. Frame the question

Restate the symptom precisely: what was observed, under what conditions,
and what was expected instead. Pull out the concrete search anchors before
searching anywhere — exact error strings, config/env var names, adapter or
provider names, endpoint paths, schema/table names. Vague anchors ("it's
slow", "login doesn't work") produce vague results in all three searches
below; spend the effort narrowing before fanning out.

Identify the owning area from the [repo map](../../../AGENTS.md#3-repo-map)
and route to any `rules/*.mdc` whose `globs` cover it — a rule's description
often states the invariant the symptom is violating. For adapter- or
connector-specific symptoms, also check `doc/connections/CONNECTOR-PLAYBOOK.md`
or the adapter's own directory under `packages/adapters/`.

## 2. Read the owning code

Trace the actual behavior at the narrowest responsible boundary — do not
stop at the first plausible-looking function. Read the real logic, not a
docstring or comment describing it; `doc/` can be stale (see `AGENTS.md`
§1). Prefer tracing a value or decision back to its producer over guessing
from a function name.

Record every claim as a `file:line` citation. A diagnosis with no code
citation is a hypothesis, not a finding — label it as such and say what
evidence would confirm or refute it.

## 3. Search this repository's public issue and PR history

Search `github.com/paperclipai/paperclip` issues and PRs for the anchors
from step 1, both open and closed, and both issues and PRs (a fix often
lands without ever filing an issue):

```sh
gh issue list -R paperclipai/paperclip --state all --search "<anchor terms>"
gh pr list -R paperclipai/paperclip --state all --search "<anchor terms>"
gh issue list -R paperclipai/paperclip --state all --search "<exact error string>"
```

For each match:

- **Open, matching:** likely the same bug — note its number, current state,
  and whether it has a linked in-flight PR worth joining instead of
  duplicating (see `CONTRIBUTING.md`, "Before You Start: Search First").
- **Closed by a PR:** read that PR's diff and description. If the fix is
  already on `master`/a release and simply hasn't reached this instance,
  that is a deployment gap, not an unfixed bug — check `releases/*.md` and
  the served commit/version before proposing a new patch.
- **Closed without a PR (wontfix, stale, not-reproducible, duplicate):**
  read why; it may rule out a hypothesis or reveal a prior investigation
  dead end worth not repeating.

Widen the search (component name alone, symptom in plain English) if exact
anchors return nothing — error text changes across versions more often
than the underlying behavior does.

## 4. Search outside GitHub

Web-search for the same anchors plus `paperclip` / `paperclipai` to find
discussion that never reached a GitHub issue: Discord mentions (the
project's `#dev` and support channels are often indexed), Stack Overflow,
Hacker News threads, blog posts, or release-note call-outs under
`releases/*.md` and `announcements/`. Look specifically for what the people
who hit this did — a workaround, a config change, a version pin — not just
confirmation that the symptom is real.

Treat anything found here as a lead, not ground truth: community reports
describe symptoms accurately far more often than they diagnose root causes
correctly. Use them to generate hypotheses to check against the actual code
in step 2, not to replace that reading.

## 5. Synthesize the diagnosis report

Combine the three sources into one report instead of three separate dumps:

- **Root cause** — the code-grounded explanation, with `file:line` citations.
  If step 2 could not fully confirm it, say so explicitly and name the
  remaining uncertainty.
- **Known-issue cross-reference** — matching GitHub issue/PR numbers, their
  state, and (if closed) what changed and whether that fix is present in
  this instance's served version.
- **External precedent** — anything found in step 4, with a link, and what
  (if anything) others did about it.
- **Recommended next action**, one of: upgrade to a commit/release that
  already contains the fix; apply a known workaround while a real fix is
  pending; file a new issue (state which `.github/ISSUE_TEMPLATE/*` fits);
  or proceed into `fix-failed-paperclip-run` to repair, test, and ship it.

If a follow-up PR or issue comment will reference this investigation, obey
`CONTRIBUTING.md`'s "No Internal Issue References": cite only public
`github.com/paperclipai/paperclip` issue/PR numbers and URLs, never an
internal/instance-local ticket id or UI link, even if that is where the
investigation started.
