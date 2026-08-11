#!/usr/bin/env bash
#
# Mirror one public issue into the private tracker.
#
# This is a full reconcile, not a per-event handler: whatever event woke it up,
# it reads the current state of the public issue and converges the private copy
# to match. That makes it idempotent, safe to re-run, and self-healing if an
# earlier run failed halfway through.
#
# Everything flows one way, public -> private. The only thing written back to
# the public repo is a single back-link comment, posted once, with GITHUB_TOKEN
# (which by design cannot re-trigger this workflow).
#
# Required environment:
#   SOURCE_REPO    owner/repo of the public issue tracker
#   MIRROR_REPO    owner/repo of the private tracker
#   ISSUE_NUMBER   public issue number to reconcile
#   PUBLIC_TOKEN   token with issues:write on SOURCE_REPO (the workflow's GITHUB_TOKEN)
#   MIRROR_TOKEN   token with issues:write on MIRROR_REPO (GitHub App installation token)
# Optional:
#   TRACKER_LABEL  label applied to every mirrored issue (default: customer-report)

set -euo pipefail

for var in SOURCE_REPO MIRROR_REPO ISSUE_NUMBER PUBLIC_TOKEN MIRROR_TOKEN; do
  if [ -z "${!var:-}" ]; then
    echo "::error::$var is not set"
    exit 1
  fi
done

TRACKER_LABEL="${TRACKER_LABEL:-customer-report}"
# Matched with the closing delimiter included, always. Without it, the marker
# for issue #7 is a substring of the marker for issue #70 and the fallback
# lookup happily returns the wrong mirror.
MARKER="crewdeck-mirror-source: ${SOURCE_REPO}#${ISSUE_NUMBER}"
MARKER_TAG="<!-- ${MARKER} -->"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Two different identities: never let the tokens cross.
pub() { GH_TOKEN="$PUBLIC_TOKEN" gh "$@"; }
mir() { GH_TOKEN="$MIRROR_TOKEN" gh "$@"; }

# `gh api --paginate` emits one JSON array per page; slurp and flatten them into one.
flatten_pages() { jq -s 'flatten'; }

# ---------------------------------------------------------------------------
# 1. Read the source of truth from the API, not the event payload.
#    The payload can be stale, and workflow_dispatch has no payload at all.
# ---------------------------------------------------------------------------
pub api "repos/${SOURCE_REPO}/issues/${ISSUE_NUMBER}" > "$WORK/issue.json"

if jq -e 'has("pull_request")' "$WORK/issue.json" >/dev/null; then
  echo "::notice::${SOURCE_REPO}#${ISSUE_NUMBER} is a pull request — nothing to mirror"
  exit 0
fi

TITLE="$(jq -r '.title' "$WORK/issue.json")"
STATE="$(jq -r '.state' "$WORK/issue.json")"
STATE_REASON="$(jq -r '.state_reason // empty' "$WORK/issue.json")"

# Whitelist rather than pass through. state_reason is a server-side enum that
# GitHub has extended before; an unrecognised value 422s the PATCH and takes
# the whole reconcile down with it. Dropping an unknown reason costs a line of
# metadata, keeping it risks losing the sync entirely.
case "$STATE_REASON" in
  completed | not_planned | reopened) ;;
  "") ;;
  *)
    echo "::notice::unrecognised state_reason '${STATE_REASON}' — syncing state without it"
    STATE_REASON=""
    ;;
esac

# Author is rendered as code, not as @mention, so mirroring never pings anyone.
#
# The gsub defuses marker spoofing: anyone can write `<!-- crewdeck-mirror-source:
# owner/repo#99 -->` into a public issue body, and once copied verbatim into the
# private repo that forged marker would make the fallback lookup for issue #99
# resolve to this mirror instead. Replacing the ASCII hyphen after "mirror" with
# a non-breaking hyphen (U+2011) leaves the text looking identical to a human
# while making it impossible for our exact-match lookups to hit it.
jq -r --arg marker "$MARKER" '
    "> **Mirrored from \(.html_url)**\n"
  + "> Reported by `\(.user.login)` · opened \(.created_at)\n"
  + "> Reply in the public thread — this copy is synced automatically and anything written here stays internal.\n"
  + "> **This body is regenerated on every sync.** Put internal notes in a comment, not up here, or they will be overwritten. Labels you add are preserved.\n\n"
  + "---\n\n"
  + (if (.body // "") == "" then "_No description provided._"
     else (.body | gsub("crewdeck-mirror-"; "crewdeck-mirror‑")) end)
  + "\n\n<!-- \($marker) -->\n"
' "$WORK/issue.json" > "$WORK/body.md"

# ---------------------------------------------------------------------------
# 2. Gather the label vocabularies. The actual label set is computed later,
#    once we know whether a mirror already exists — see section 4.
# ---------------------------------------------------------------------------
if ! mir api "repos/${MIRROR_REPO}/labels/${TRACKER_LABEL}" >/dev/null 2>&1; then
  mir api --method POST "repos/${MIRROR_REPO}/labels" \
    -f name="${TRACKER_LABEL}" \
    -f color="1d76db" \
    -f description="Mirrored from the public ${SOURCE_REPO} tracker" >/dev/null
  echo "::notice::created label '${TRACKER_LABEL}' on ${MIRROR_REPO}"
fi

# What the target repo will accept: applying a label it doesn't have is a hard
# API error, so anything outside this set has to be dropped.
mir api --paginate "repos/${MIRROR_REPO}/labels?per_page=100" \
  | flatten_pages | jq 'map(.name)' > "$WORK/target_labels.json"

# Every label the public repo is capable of emitting. Anything on the mirror
# outside this set was put there by the internal team — see section 4.
pub api --paginate "repos/${SOURCE_REPO}/labels?per_page=100" \
  | flatten_pages | jq 'map(.name)' > "$WORK/public_vocabulary.json"

jq '[.labels[].name]' "$WORK/issue.json" > "$WORK/src_labels.json"

# ---------------------------------------------------------------------------
# 3. Find the existing mirror.
#    Primary lookup is the back-link comment on the public issue: a direct API
#    read, strongly consistent, no dependence on the search index.
#    Fallback scans issues carrying the tracker label for the body marker,
#    which covers a run that created the mirror but died before back-linking.
# ---------------------------------------------------------------------------
# Only comments this workflow wrote are trusted. Anyone can post
# `<!-- crewdeck-mirror-target: 123 -->` on a public issue, and without this
# filter that forged back-link would point the sync at an arbitrary internal
# issue and overwrite its title, body, labels and state.
BACKLINK_AUTHOR="${BACKLINK_AUTHOR:-github-actions[bot]}"

MIRROR_NUMBER="$(pub api --paginate "repos/${SOURCE_REPO}/issues/${ISSUE_NUMBER}/comments?per_page=100" \
  | flatten_pages | jq -r --arg author "$BACKLINK_AUTHOR" \
    'map(select(.user.login == $author and .user.type == "Bot") | .body // "") | join("\n")' \
  | grep -oE '<!-- crewdeck-mirror-target: [0-9]+ -->' | tail -n1 | grep -oE '[0-9]+' || true)"

if [ -n "$MIRROR_NUMBER" ] && ! mir api "repos/${MIRROR_REPO}/issues/${MIRROR_NUMBER}" >/dev/null 2>&1; then
  echo "::warning::back-link points at ${MIRROR_REPO}#${MIRROR_NUMBER}, which is unreachable — re-resolving"
  MIRROR_NUMBER=""
fi

if [ -z "$MIRROR_NUMBER" ]; then
  MIRROR_NUMBER="$(mir api --paginate "repos/${MIRROR_REPO}/issues?state=all&labels=${TRACKER_LABEL}&per_page=100" \
    | flatten_pages | jq -r --arg m "$MARKER_TAG" \
      'map(select((.body // "") | contains($m))) | .[0].number // empty')"
fi

# ---------------------------------------------------------------------------
# 4. Work out the label set.
#
#    PATCH /issues/{n} REPLACES the label array, it does not merge. Computing
#    it from the public issue alone would mean that every customer comment
#    wipes whatever triage the internal team has applied — the crewdeck:*
#    priority and task labels would survive exactly until the reporter says
#    "thanks". So: keep anything on the mirror that the public repo could not
#    have produced, and let the public side own only its own vocabulary.
# ---------------------------------------------------------------------------
if [ -n "$MIRROR_NUMBER" ]; then
  mir api "repos/${MIRROR_REPO}/issues/${MIRROR_NUMBER}" --jq '[.labels[].name]' \
    > "$WORK/mirror_labels.json"
else
  echo '[]' > "$WORK/mirror_labels.json"
fi

LABELS="$(jq -n \
  --slurpfile target "$WORK/target_labels.json" \
  --slurpfile source "$WORK/src_labels.json" \
  --slurpfile vocabulary "$WORK/public_vocabulary.json" \
  --slurpfile mirror "$WORK/mirror_labels.json" \
  --arg tracker "$TRACKER_LABEL" \
  '($mirror[0] | map(select(. as $l | $vocabulary[0] | index($l) == null)))
   + ($source[0] | map(select(. as $l | $target[0] | index($l) != null)))
   + [$tracker] | unique')"

KEPT="$(jq -n -r \
  --slurpfile vocabulary "$WORK/public_vocabulary.json" \
  --slurpfile mirror "$WORK/mirror_labels.json" \
  --arg tracker "$TRACKER_LABEL" \
  '$mirror[0] | map(select(. != $tracker and (. as $l | $vocabulary[0] | index($l) == null))) | join(", ")')"
if [ -n "$KEPT" ]; then
  echo "::notice::internal labels preserved on ${MIRROR_REPO}#${MIRROR_NUMBER}: ${KEPT}"
fi

DROPPED="$(jq -n -r \
  --slurpfile target "$WORK/target_labels.json" \
  --slurpfile source "$WORK/src_labels.json" \
  '$source[0] | map(select(. as $l | $target[0] | index($l) == null)) | join(", ")')"
if [ -n "$DROPPED" ]; then
  echo "::notice::labels not present on ${MIRROR_REPO}, not applied: ${DROPPED}"
fi

# ---------------------------------------------------------------------------
# 5. Create if new, then reconcile title / body / labels / state either way.
# ---------------------------------------------------------------------------
CREATED=false
if [ -z "$MIRROR_NUMBER" ]; then
  jq -n --arg title "$TITLE" --rawfile body "$WORK/body.md" --argjson labels "$LABELS" \
    '{title: $title, body: $body, labels: $labels}' > "$WORK/create.json"

  MIRROR_NUMBER="$(mir api --method POST "repos/${MIRROR_REPO}/issues" \
    --input "$WORK/create.json" --jq '.number')"
  CREATED=true
  echo "::notice::created ${MIRROR_REPO}#${MIRROR_NUMBER}"

  # Back-link with GITHUB_TOKEN: events it raises cannot re-trigger workflows,
  # so there is no path back into this job.
  jq -n --arg n "$MIRROR_NUMBER" \
    '{body: "Thanks for the report — we have logged this in our internal tracker and will follow up in this thread.\n\n<!-- crewdeck-mirror-target: \($n) -->"}' \
    > "$WORK/backlink.json"
  pub api --method POST "repos/${SOURCE_REPO}/issues/${ISSUE_NUMBER}/comments" \
    --input "$WORK/backlink.json" >/dev/null
fi

# State is only pushed when the public issue's state actually changed. Syncing
# it on every event means the internal copy gets reopened whenever a reporter
# comments "thanks, fixed!" on a public issue the team already closed.
# SYNC_STATE is set by the workflow from the triggering action; default to
# syncing so a direct/manual invocation still converges.
if [ "${SYNC_STATE:-true}" = "true" ]; then
  jq -n --arg title "$TITLE" --rawfile body "$WORK/body.md" --argjson labels "$LABELS" \
    --arg state "$STATE" --arg reason "$STATE_REASON" \
    '{title: $title, body: $body, labels: $labels, state: $state}
     + (if $reason == "" then {} else {state_reason: $reason} end)' > "$WORK/patch.json"
else
  jq -n --arg title "$TITLE" --rawfile body "$WORK/body.md" --argjson labels "$LABELS" \
    '{title: $title, body: $body, labels: $labels}' > "$WORK/patch.json"
fi

mir api --method PATCH "repos/${MIRROR_REPO}/issues/${MIRROR_NUMBER}" \
  --input "$WORK/patch.json" >/dev/null

# ---------------------------------------------------------------------------
# 5. Forward any public comment that isn't already mirrored. Each mirrored
#    comment carries the source comment id, so this converges rather than
#    duplicating, and backfills threads that predate the workflow.
# ---------------------------------------------------------------------------
mir api --paginate "repos/${MIRROR_REPO}/issues/${MIRROR_NUMBER}/comments?per_page=100" \
  | flatten_pages | jq -r 'map(.body // "") | join("\n")' > "$WORK/mirrored.txt"

pub api --paginate "repos/${SOURCE_REPO}/issues/${ISSUE_NUMBER}/comments?per_page=100" \
  | flatten_pages > "$WORK/src_comments.json"

FORWARDED=0
while read -r cid; do
  [ -n "$cid" ] || continue
  # Closing delimiter included so comment id 123 doesn't match 1234.
  if grep -qF "<!-- crewdeck-mirror-comment: ${cid} -->" "$WORK/mirrored.txt"; then
    continue
  fi

  jq --argjson id "$cid" '
    .[] | select(.id == $id)
    | {body: ("> [Comment](\(.html_url)) by `\(.user.login)` · \(.created_at)\n\n"
              + (if (.body // "") == "" then "_Empty comment._"
                 else (.body | gsub("crewdeck-mirror-"; "crewdeck-mirror‑")) end)
              + "\n\n<!-- crewdeck-mirror-comment: \($id) -->")}
  ' "$WORK/src_comments.json" > "$WORK/comment.json"

  mir api --method POST "repos/${MIRROR_REPO}/issues/${MIRROR_NUMBER}/comments" \
    --input "$WORK/comment.json" >/dev/null
  FORWARDED=$((FORWARDED + 1))
done < <(jq -r '
  .[]
  | select(.user.type != "Bot")
  | select((.body // "") | contains("crewdeck-mirror-target:") | not)
  | .id
' "$WORK/src_comments.json")

# ---------------------------------------------------------------------------
# 6. Summary
# ---------------------------------------------------------------------------
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### Issue mirror"
    echo
    echo "| | |"
    echo "|---|---|"
    echo "| Source | \`${SOURCE_REPO}#${ISSUE_NUMBER}\` |"
    echo "| Mirror | \`${MIRROR_REPO}#${MIRROR_NUMBER}\` |"
    echo "| Action | $([ "$CREATED" = true ] && echo "created" || echo "updated") |"
    echo "| State | ${STATE} |"
    echo "| Comments forwarded | ${FORWARDED} |"
  } >> "$GITHUB_STEP_SUMMARY"
fi

echo "::notice::${SOURCE_REPO}#${ISSUE_NUMBER} -> ${MIRROR_REPO}#${MIRROR_NUMBER} (${FORWARDED} comment(s) forwarded)"
