#!/usr/bin/env bash
# skills/release-burndown/scripts/burndown.sh: a release burn-down from the repo's GitHub issues.
# Per UTC day since the release window opened: issues found (opened), closed and still open; the
# closing rate against the finding rate over a trailing window; a forecast of the day open work
# reaches zero, or "not converging" when issues are found as fast as they close; the top open issues.
# Scope is every issue, or only those with --label (the release's label or milestone stand-in).
# Usage: burndown.sh --since YYYY-MM-DD [--until YYYY-MM-DD] [--label NAME] [--window DAYS]
#                    [--top N] [--repo OWNER/NAME] [--input issues.json]
# --input reads a saved `gh issue list --json number,title,state,createdAt,closedAt,labels` array
# (tests, offline reruns); without it the script fetches with gh.
set -euo pipefail

die() { echo "burndown: $*" >&2; exit 2; }

SINCE="" UNTIL="" LABEL="" WINDOW=7 TOP=10 REPO="" INPUT=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --since) SINCE="${2:-}"; shift 2 ;;
    --until) UNTIL="${2:-}"; shift 2 ;;
    --label) LABEL="${2:-}"; shift 2 ;;
    --window) WINDOW="${2:-}"; shift 2 ;;
    --top) TOP="${2:-}"; shift 2 ;;
    --repo) REPO="${2:-}"; shift 2 ;;
    --input) INPUT="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,11p' "$0"; exit 0 ;;
    *) die "unknown argument: $1" ;;
  esac
done

date_ok() { [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; }
[[ -n "$SINCE" ]] || die "--since YYYY-MM-DD is required (the day the release window opened)"
date_ok "$SINCE" || die "--since must be YYYY-MM-DD, got '$SINCE'"
[[ -n "$UNTIL" ]] || UNTIL="$(date -u +%Y-%m-%d)"
date_ok "$UNTIL" || die "--until must be YYYY-MM-DD, got '$UNTIL'"
[[ "$WINDOW" =~ ^[1-9][0-9]*$ ]] || die "--window must be a positive whole number of days"
[[ "$TOP" =~ ^[0-9]+$ ]] || die "--top must be a whole number"
[[ "$SINCE" < "$UNTIL" || "$SINCE" == "$UNTIL" ]] || die "--since $SINCE is after --until $UNTIL"
command -v jq >/dev/null || die "jq is required"

if [[ -n "$INPUT" ]]; then
  [[ -r "$INPUT" ]] || die "cannot read --input $INPUT"
  DATA="$(cat "$INPUT")"
else
  command -v gh >/dev/null || die "gh is required without --input"
  args=(issue list --state all --limit 5000 --json number,title,state,createdAt,closedAt,labels)
  [[ -n "$REPO" ]] && args+=(-R "$REPO")
  DATA="$(gh "${args[@]}")"
fi

echo "$DATA" | jq -r --arg since "$SINCE" --arg until "$UNTIL" --arg label "$LABEL" \
  --argjson window "$WINDOW" --argjson top "$TOP" '
  def day: .[0:10];
  def nextday: (strptime("%Y-%m-%d") | mktime + 86400 | strftime("%Y-%m-%d"));
  def days($a; $b): [ $a | recurse(if . < $b then nextday else empty end) ];
  def r1: (. * 10 | round) / 10;
  # Right-align in n columns (jq gives null for a string times zero or less; null + string is the string).
  def pad($n): tostring | (" " * ($n - length)) + .;
  # Open at the end of day d: created on or before d, not closed on or before d.
  def open_at($d): [ .[] | select((.createdAt | day) <= $d and (.closedAt == null or (.closedAt | day) > $d)) ] | length;
  def prio: ([.labels[].name] as $l |
    if ($l | index("security")) then 0 elif ($l | any(test("^(p0|P0)"))) then 1
    elif ($l | index("bug")) then 2 else 3 end);

  [ .[] | select($label == "" or ([.labels[].name] | index($label))) ] as $all
  | ($since | strptime("%Y-%m-%d") | mktime - 86400 | strftime("%Y-%m-%d")) as $eve
  | days($since; $until) as $ds
  | ($all | open_at($eve)) as $start
  | [ $ds[] as $d | {
        d: $d,
        found: ([ $all[] | select((.createdAt | day) == $d) ] | length),
        closed: ([ $all[] | select(.closedAt != null and (.closedAt | day) == $d) ] | length),
        open: ($all | open_at($d)) } ] as $rows
  | ($rows[-($window):]) as $w
  | ($w | length) as $wn
  | (([ $w[].found ] | add) / $wn) as $fr
  | (([ $w[].closed ] | add) / $wn) as $cr
  | ($rows[-1].open) as $now
  | ($cr - $fr) as $net
  | "Release burn-down \($since) to \($until)" + (if $label != "" then ", label \($label)" else ", all issues" end),
    "Open when the window opened: \($start)",
    "Found since: \([ $rows[].found ] | add)",
    "Closed since: \([ $rows[].closed ] | add)",
    "Open now: \($now) (\(if $now > $start then "up \($now - $start)" elif $now < $start then "down \($start - $now)" else "no change" end))",
    "Last \($wn) day(s): closing \($cr | r1) a day, finding \($fr | r1) a day, net \($net | r1) a day",
    (if $now == 0 then "Forecast: burned down"
     elif $net <= 0 then "Forecast: not converging (issues are found as fast as or faster than they close)"
     else ($now / $net | ceil) as $n
       | "Forecast: about \($n) day(s) to zero at this rate, near \($until | strptime("%Y-%m-%d") | mktime + ($n * 86400) | strftime("%Y-%m-%d"))"
     end),
    "",
    "day        found closed open",
    ($rows[] | "\(.d) \(.found | pad(5)) \(.closed | pad(6)) \(.open | pad(4))"),
    (if $top > 0 then
      "",
      "Top open issues (security, then p0, then bug, oldest first):",
      ([ $all[] | select(.closedAt == null) ] | sort_by(prio, .createdAt) | .[0:$top][]
        | "#\(.number) \(.createdAt | day) \(.title)")
     else empty end)
'
