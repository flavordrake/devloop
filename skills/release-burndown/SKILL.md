---
name: release-burndown
description: Use when the user says "burn down", "burndown", "burn down to release?", "release burn-down", "how close is the release", "are we converging", or "/release-burndown". Reports the release's remaining work as a burn-down - open release-scope issues, how fast they close against how fast new work is found, a forecast date or "not converging", and the top open issues - then picks the next work from it.
---

# Release burn-down

"Burn down" is the standard agile measure of remaining work against time for one release. The user asking "burn down to release?" wants four things, in this order, and then wants the work to continue:

1. The release: which tagged version it is and when its window opened.
2. The numbers: open now against open at the start, issues closed and issues found per day, and the net rate.
3. The forecast: the day open work reaches zero at the trailing rate, or "not converging".
4. The top open issues, and what is being done about them now.

A release is a tagged, versioned release (for example `v0.2.0`), not a build or a deploy. Shipping builds is progress toward it, not the release.

## Terms (say them in the report when first used)

- Scope: the issues that must close before the tag. Every issue counts only when the project has no release label or milestone; otherwise only the labelled ones.
- Found: an issue opened in the window, whether a new bug or new work (scope change, also called scope creep or emergent work).
- Closed: an issue closed in the window. That is the burn.
- Net rate: closed a day minus found a day over the trailing window (7 days, or the window's length if shorter). A positive net burns down; zero or less is not converging.
- Baseline: the scope set when the window opened. A one-time dump of review findings is the baseline, not discovery: open the window the day after it, or the dump swamps the found rate.

A burn-down line alone hides scope change: the line stays flat both when nothing closes and when closing and finding balance. Always report found and closed separately (the burn-up view) beside the open count.

## 1. Pin the release and its window

- The release: the next version after the last tag (`git describe --tags --abbrev=0`; a release candidate tag `vX.Y.Z-rc.N` names the release `vX.Y.Z`). The project's `AGENTS.md` may name it.
- The window opens at the pre-release review or the last release candidate, whichever is later. When a review filed its findings in bulk on one day, open the window the day after it (see Baseline).
- The scope: a release label or milestone if the project has one. If it has none and open issues exceed what can close before the user's target, propose a release scope as a decision with a default (security and data loss, owner-reported bugs, P0s in; small edges out) rather than burning down everything.

## 2. Run the numbers

```bash
${CLAUDE_PLUGIN_ROOT}/skills/release-burndown/scripts/burndown.sh --since <window start> [--label <scope label>] [--top 10]
```

The script needs `gh` and `jq`. It prints open at the start, found, closed, open now, the trailing rates, the forecast, a day-by-day table and the top open issues (security, then p0, then bug, oldest first). Run it once per scope that matters, for example all bugs and security alone. `--input` reads a saved `gh issue list --json number,title,state,createdAt,closedAt,labels` array to rerun offline.

## 3. Report

Follow the project's report rules. A phone-first, low-vision default:

- Lead with the verdict in one sentence: converging by a date, or not converging and why.
- One short section each: the numbers (open now and at the start, closed and found a day), the forecast, the top issues in plain words, and the work started on them now.
- No issue numbers in the prose when the project's rules say so; say what each issue is.
- A chart only if the surface draws one: open, cumulative found and cumulative closed per day.

## 4. Act

The question is also a go-ahead to keep burning down: pick the top items from the list, delegate or fix them under the project's normal rules, and say what started. When the forecast is "not converging" because scope keeps growing, say so plainly and propose a scope cut as a decision; do not silently drop issues.

## Anti-patterns

- Reporting shipped builds as the burn-down.
- A single open count with no found and closed rates.
- Counting a review's one-day finding dump as the trailing find rate.
- A forecast from fewer than two days of data presented as firm: say how many days it rests on.
