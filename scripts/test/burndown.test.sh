#!/usr/bin/env bash
# Tests for skills/release-burndown/scripts/burndown.sh: open at the window's start, found and closed per day,
# the trailing rates, the converging and not-converging forecasts, the label scope and the top list's order.
# Usage: scripts/test/burndown.test.sh   (exit 0 = all pass)
set -euo pipefail

DEVLOOP="$(cd "$(dirname "$0")/../.." && pwd)"
BD="$DEVLOOP/skills/release-burndown/scripts/burndown.sh"
T="$(mktemp -d -t burndown-test.XXXXXX)"
trap 'rm -rf "$T"' EXIT

FAILS=0
has() { if grep -qF -- "$2" <<<"$3"; then echo "PASS $1"; else echo "FAIL $1: no line '$2' in:"; echo "$3"; FAILS=$((FAILS + 1)); fi; }

# Five issues: #1 open before the window and closed in it; #2 open before and still open; #3 found and closed in
# the window; #4 a security bug found in the window; #5 closed before the window (never counted).
cat > "$T/converging.json" <<'JSON'
[
 {"number":1,"title":"old bug","state":"CLOSED","createdAt":"2026-01-01T10:00:00Z","closedAt":"2026-01-11T09:00:00Z","labels":[{"name":"bug"}]},
 {"number":2,"title":"old feature","state":"OPEN","createdAt":"2026-01-02T10:00:00Z","closedAt":null,"labels":[{"name":"enhancement"}]},
 {"number":3,"title":"new bug","state":"CLOSED","createdAt":"2026-01-10T12:00:00Z","closedAt":"2026-01-12T12:00:00Z","labels":[{"name":"bug"}]},
 {"number":4,"title":"new hole","state":"OPEN","createdAt":"2026-01-11T12:00:00Z","closedAt":null,"labels":[{"name":"bug"},{"name":"security"}]},
 {"number":5,"title":"ancient","state":"CLOSED","createdAt":"2025-12-01T00:00:00Z","closedAt":"2025-12-02T00:00:00Z","labels":[{"name":"bug"}]}
]
JSON

out="$("$BD" --input "$T/converging.json" --since 2026-01-10 --until 2026-01-12 --window 3)"
has "open at the start" "Open when the window opened: 2" "$out"
has "found since" "Found since: 2" "$out"
has "closed since" "Closed since: 2" "$out"
has "open now" "Open now: 2 (no change)" "$out"
has "day row found" "2026-01-10     1      0    3" "$out"
has "day row closed" "2026-01-12     0      1    2" "$out"
has "rates" "closing 0.7 a day, finding 0.7 a day, net 0 a day" "$out"
has "flat is not converging" "Forecast: not converging" "$out"
has "security first in the top list" "#4 2026-01-11 new hole" "$(grep -A1 'Top open issues' <<<"$out" | tail -n 1)"

out="$("$BD" --input "$T/converging.json" --since 2026-01-10 --until 2026-01-12 --window 3 --label bug)"
has "label scope start" "Open when the window opened: 1" "$out"
has "label scope names it" "label bug" "$out"

# Converging: three open at the start, one closed each day, none found.
cat > "$T/down.json" <<'JSON'
[
 {"number":1,"title":"a","state":"CLOSED","createdAt":"2026-02-01T00:00:00Z","closedAt":"2026-02-10T01:00:00Z","labels":[]},
 {"number":2,"title":"b","state":"OPEN","createdAt":"2026-02-01T00:00:00Z","closedAt":null,"labels":[]},
 {"number":3,"title":"c","state":"OPEN","createdAt":"2026-02-01T00:00:00Z","closedAt":null,"labels":[]},
 {"number":4,"title":"d","state":"CLOSED","createdAt":"2026-02-01T00:00:00Z","closedAt":"2026-02-11T01:00:00Z","labels":[]}
]
JSON
out="$("$BD" --input "$T/down.json" --since 2026-02-10 --until 2026-02-11 --top 0)"
has "converging forecast" "Forecast: about 2 day(s) to zero at this rate, near 2026-02-13" "$out"
has "down count" "Open now: 2 (down 2)" "$out"
if grep -q "Top open issues" <<<"$out"; then echo "FAIL --top 0 still lists"; FAILS=$((FAILS + 1)); else echo "PASS --top 0 lists nothing"; fi

if "$BD" --input "$T/down.json" 2>/dev/null; then echo "FAIL no --since accepted"; FAILS=$((FAILS + 1)); else echo "PASS --since required"; fi
if "$BD" --input "$T/down.json" --since 2026-2-1 2>/dev/null; then echo "FAIL bad date accepted"; FAILS=$((FAILS + 1)); else echo "PASS bad date refused"; fi

if [ "$FAILS" -ne 0 ]; then
  echo "$FAILS case(s) failed"
  exit 1
fi
echo "all burndown cases passed"
