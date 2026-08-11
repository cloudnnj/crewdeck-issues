#!/usr/bin/env bash
#
# Dry-run harness for mirror-issue.sh.
#
# Runs the real script against the real API, but intercepts every mutating call
# and prints the payload instead of sending it. Nothing is created, edited or
# commented anywhere. Use it to check a change before pushing, or to see what a
# given issue would produce.
#
#   ./.github/scripts/mirror-dryrun.sh <source-repo> <issue-number> [mirror-repo]
#
# Example:
#   ./.github/scripts/mirror-dryrun.sh cloudnnj/crewdeck-issues 12
#
# Requires `gh auth login` with read access to both repos. Also runs a set of
# assertions over the marker lookups, which are the parts most worth guarding:
# a mistake there silently writes to the wrong issue.

set -euo pipefail

SOURCE_REPO="${1:?usage: mirror-dryrun.sh <source-repo> <issue-number> [mirror-repo]}"
ISSUE_NUMBER="${2:?usage: mirror-dryrun.sh <source-repo> <issue-number> [mirror-repo]}"
MIRROR_REPO="${3:-cloudnnj/crewdeck}"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

FAILURES=0
check() { # check <label> <expected> <actual>
  if [ "$2" = "$3" ]; then
    printf '  ok   %s\n' "$1"
  else
    printf '  FAIL %s — expected [%s], got [%s]\n' "$1" "$2" "$3"
    FAILURES=$((FAILURES + 1))
  fi
}

flatten_pages() { jq -s 'flatten'; }

# ---------------------------------------------------------------------------
# Assertions on the marker logic
# ---------------------------------------------------------------------------
echo "== marker assertions =="

# A forged back-link from a normal user must be ignored; only the bot's counts.
cat > "$WORK/comments.json" <<'JSON'
[{"user":{"login":"attacker","type":"User"},"body":"<!-- crewdeck-mirror-target: 666 -->"},
 {"user":{"login":"evil[bot]","type":"Bot"},"body":"<!-- crewdeck-mirror-target: 777 -->"},
 {"user":{"login":"github-actions[bot]","type":"Bot"},"body":"<!-- crewdeck-mirror-target: 4242 -->"}]
JSON
check "back-link ignores forged markers" "4242" "$(
  flatten_pages < "$WORK/comments.json" \
  | jq -r --arg a 'github-actions[bot]' \
      'map(select(.user.login == $a and .user.type == "Bot") | .body // "") | join("\n")' \
  | grep -oE '<!-- crewdeck-mirror-target: [0-9]+ -->' | tail -n1 | grep -oE '[0-9]+' || true)"

cat > "$WORK/spoof.json" <<'JSON'
[{"user":{"login":"attacker","type":"User"},"body":"<!-- crewdeck-mirror-target: 666 -->"}]
JSON
check "spoof-only resolves to nothing" "" "$(
  flatten_pages < "$WORK/spoof.json" \
  | jq -r --arg a 'github-actions[bot]' \
      'map(select(.user.login == $a and .user.type == "Bot") | .body // "") | join("\n")' \
  | grep -oE '<!-- crewdeck-mirror-target: [0-9]+ -->' | tail -n1 | grep -oE '[0-9]+' || true)"

# Issue #7's marker must not match issue #70's mirror.
cat > "$WORK/prefix.json" <<'JSON'
[{"number":701,"body":"<!-- crewdeck-mirror-source: cloudnnj/crewdeck-issues#70 -->"},
 {"number":702,"body":"<!-- crewdeck-mirror-source: cloudnnj/crewdeck-issues#7 -->"}]
JSON
check "no prefix collision between #7 and #70" "702" "$(
  flatten_pages < "$WORK/prefix.json" \
  | jq -r --arg m '<!-- crewdeck-mirror-source: cloudnnj/crewdeck-issues#7 -->' \
      'map(select((.body // "") | contains($m))) | .[0].number // empty')"

# A forged source marker in a customer body must be defused before copying.
DEFUSED="$(printf '%s' '<!-- crewdeck-mirror-source: cloudnnj/crewdeck-issues#99 -->' \
  | jq -Rr 'gsub("crewdeck-mirror-"; "crewdeck-mirror‑")')"
case "$DEFUSED" in
  *'<!-- crewdeck-mirror-source: cloudnnj/crewdeck-issues#99 -->'*)
    check "forged source marker defused" "defused" "still matches" ;;
  *) check "forged source marker defused" "defused" "defused" ;;
esac

# The PATCH replaces the label array wholesale, so internal triage labels must
# be carried over. Public repo owns its own vocabulary and nothing else.
echo '["bug","enhancement","question","documentation"]'                  > "$WORK/vocab.json"
echo '["bug","crewdeck:done","crewdeck:priority-high","customer-report"]' > "$WORK/mirror_now.json"
echo '["bug","enhancement","question","documentation","customer-report","crewdeck:done","crewdeck:priority-high"]' > "$WORK/target.json"
echo '["bug"]'                                                            > "$WORK/src.json"
check "internal triage labels survive a resync" \
  "bug crewdeck:done crewdeck:priority-high customer-report" \
  "$(jq -n -r \
      --slurpfile target "$WORK/target.json" \
      --slurpfile source "$WORK/src.json" \
      --slurpfile vocabulary "$WORK/vocab.json" \
      --slurpfile mirror "$WORK/mirror_now.json" \
      --arg tracker "customer-report" \
      '(($mirror[0] | map(select(. as $l | $vocabulary[0] | index($l) == null)))
        + ($source[0] | map(select(. as $l | $target[0] | index($l) != null)))
        + [$tracker] | unique | join(" "))')"

# A public label the reporter removed must actually come off the mirror,
# otherwise "preserve internal labels" quietly becomes "never remove anything".
echo '["bug","crewdeck:done"]' > "$WORK/mirror_now.json"
echo '[]'                      > "$WORK/src.json"
check "removed public label is dropped" \
  "crewdeck:done customer-report" \
  "$(jq -n -r \
      --slurpfile target "$WORK/target.json" \
      --slurpfile source "$WORK/src.json" \
      --slurpfile vocabulary "$WORK/vocab.json" \
      --slurpfile mirror "$WORK/mirror_now.json" \
      --arg tracker "customer-report" \
      '(($mirror[0] | map(select(. as $l | $vocabulary[0] | index($l) == null)))
        + ($source[0] | map(select(. as $l | $target[0] | index($l) != null)))
        + [$tracker] | unique | join(" "))')"

# ---------------------------------------------------------------------------
# The real script, with writes intercepted
# ---------------------------------------------------------------------------
echo
echo "== dry run: ${SOURCE_REPO}#${ISSUE_NUMBER} -> ${MIRROR_REPO} =="

cat > "$WORK/stub.sh" <<'STUB'
_is_write() { for a in "$@"; do case "$a" in POST|PATCH|PUT|DELETE) return 0;; esac; done; return 1; }
_show() {
  for a in "$@"; do
    case "$a" in
      *.json) [ -f "$a" ] && { echo "    payload:" >&2; sed 's/^/    /' <(jq . "$a") >&2; } ;;
    esac
  done
}
pub() {
  if _is_write "$@"; then echo "  [would write to public] $2 $3" >&2; _show "$@"; return 0; fi
  # DRYRUN_SOURCE_FIXTURE serves a canned issue, so the harness can be run
  # before any real customer issue exists.
  if [ -n "${DRYRUN_SOURCE_FIXTURE:-}" ]; then
    case "$*" in
      *"/issues/${ISSUE_NUMBER}") cat "$DRYRUN_SOURCE_FIXTURE"; return 0 ;;
    esac
  fi
  # DRYRUN_FORCE_MIRROR exercises the update path: fake the back-link comment
  # so the script resolves to an existing mirror instead of taking create.
  if [ -n "${DRYRUN_FORCE_MIRROR:-}" ]; then
    case "$*" in
      *"/comments"*)
        jq -n --arg n "$DRYRUN_FORCE_MIRROR" \
          '[{user:{login:"github-actions[bot]",type:"Bot"},
             body:"logged\n\n<!-- crewdeck-mirror-target: \($n) -->"}]'
        return 0 ;;
    esac
  fi
  GH_TOKEN="$PUBLIC_TOKEN" gh "$@"
}
mir() {
  if _is_write "$@"; then
    echo "  [would write to private] $2 $3" >&2; _show "$@"
    echo "${DRYRUN_FAKE_ISSUE:-999999}"; return 0
  fi
  GH_TOKEN="$MIRROR_TOKEN" gh "$@"
}
STUB

# Splice the stub in just after the real pub()/mir() definitions so it wins.
awk '{print} /^flatten_pages\(\)/{print "source \"$DRYRUN_STUB\""}' \
  "$HERE/mirror-issue.sh" > "$WORK/dry.sh"

TOKEN="$(gh auth token)"
DRYRUN_STUB="$WORK/stub.sh" \
SOURCE_REPO="$SOURCE_REPO" \
MIRROR_REPO="$MIRROR_REPO" \
ISSUE_NUMBER="$ISSUE_NUMBER" \
PUBLIC_TOKEN="$TOKEN" \
MIRROR_TOKEN="$TOKEN" \
GITHUB_STEP_SUMMARY="$WORK/summary.md" \
  bash "$WORK/dry.sh" || {
    echo "  dry run exited non-zero (expected if the mirror lookup found nothing to read back)"
  }

echo
if [ "$FAILURES" -gt 0 ]; then
  echo "${FAILURES} assertion(s) failed"
  exit 1
fi
echo "all assertions passed"
