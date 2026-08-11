# Issue mirror — setup and operations

Customer issues filed in this public repo are copied into the private tracker
(`cloudnnj/crewdeck` by default) by
[`.github/workflows/mirror-issues.yml`](workflows/mirror-issues.yml).

Traffic is **one way, public → private**. The only thing the workflow writes
back here is a single "we've logged this" comment on the public issue. Internal
discussion in the private copy never flows outward.

---

## Why a GitHub App

A workflow's built-in `GITHUB_TOKEN` is scoped to the repo it runs in and
**cannot** write to another repository, even inside the same org. Something
else has to grant that access.

A GitHub App is the right instrument here because this repo is public:

- The token is minted per run and expires in an hour.
- It is scoped to exactly one repository (`repositories:` in the workflow), so
  a compromise of this repo's secrets does not expose the rest of the org.
- Permissions are limited to Issues, not `contents`, so private source code is
  out of reach.
- It is not tied to a person, so it survives offboarding and needs no rotation.

A classic PAT with `repo` scope would work and is a bad idea: it grants
read/write on **every** private repo in the org, stored in a public repo's
secret store.

## One-time setup

### 1. Create the App

<https://github.com/organizations/cloudnnj/settings/apps/new>

| Field | Value |
|---|---|
| Name | `CrewDeck Issue Mirror` |
| Homepage URL | `https://crewdeck.ai` |
| Webhook | **uncheck Active** — the App is never called, it only signs tokens |
| Repository permissions | **Issues: Read and write**. Nothing else. |
| Where can this be installed | Only on this account |

Create it, note the **App ID**, then **Generate a private key** and keep the
downloaded `.pem`.

### 2. Install it on the private repo

App settings → **Install App** → `cloudnnj` → **Only select repositories** →
`crewdeck`.

It does **not** need to be installed on `crewdeck-issues`. The public side runs
on `GITHUB_TOKEN`.

### 3. Add the secrets to this repo

```bash
gh secret set MIRROR_APP_ID          --repo cloudnnj/crewdeck-issues --body '<app id>'
gh secret set MIRROR_APP_PRIVATE_KEY --repo cloudnnj/crewdeck-issues < path/to/key.pem
```

Both are org-visible if you'd rather set them once at the org level; the
workflow reads them either way.

### 4. Optional configuration

Repository variables, not secrets — change them without touching the workflow:

```bash
# Where issues land. Defaults to cloudnnj/crewdeck.
gh variable set MIRROR_REPO --repo cloudnnj/crewdeck-issues --body 'cloudnnj/crewdeck'

# Label applied to every mirrored issue. Defaults to customer-report.
# Created automatically on the target repo if missing.
gh variable set MIRROR_TRACKER_LABEL --repo cloudnnj/crewdeck-issues --body 'customer-report'
```

### 5. Merge to `main`, then verify

`issues` events always run the workflow **and** the checked-out script from the
default branch, and `workflow_dispatch` doesn't appear at all until the workflow
file exists there. Nothing works from a feature branch — merge first.

Then run it by hand against an existing public issue. This is also how you
backfill issues filed before the workflow existed:

```bash
gh workflow run mirror-issues.yml \
  --repo cloudnnj/crewdeck-issues \
  -f issue_number=1

gh run watch --repo cloudnnj/crewdeck-issues
```

Re-running against the same issue is safe: it updates the existing mirror
rather than creating a second one.

---

## Changing the workflow

Before pushing a change to `mirror-issue.sh`, run it against the real API with
every write intercepted:

```bash
./.github/scripts/mirror-dryrun.sh cloudnnj/crewdeck-issues 12
```

It prints the exact payloads that would have been sent, creating nothing, and
asserts the marker-lookup behaviour described under
[Marker spoofing](#marker-spoofing). Needs `gh auth login` with read access to
both repos; no App credentials required.

---

## What gets synced

| Public event | Effect on the private copy |
|---|---|
| Issue opened | Issue created, back-link comment posted publicly |
| Title or body edited | Title and body updated |
| Label added or removed | Labels re-synced |
| Closed / reopened | State and close reason re-synced |
| Comment or edit on a closed public issue | State left alone — see below |
| Comment posted | Comment appended with author and timestamp |
| Comment by a bot | Ignored |
| Pull request thread | Ignored |

Every run is a **full reconcile**: whatever triggered it, the workflow reads the
current state of the public issue and converges the private copy to match. It
is idempotent, and a failed run heals on the next event or a manual re-run.

### The mirrored issue

Body is prefixed with provenance — source URL, reporter, timestamp — then the
verbatim public body. The reporter's login is rendered as code, not as an
`@mention`, so mirroring never pings anyone.

**The body is regenerated on every sync.** Internal notes typed into the
mirrored body will be overwritten the next time the customer comments. Put them
in a comment instead. The header on every mirrored issue says so.

### What the private side keeps

A reconcile `PATCH`es the label array, and that call **replaces** rather than
merges. Computing the array from the public issue alone would mean triage is
destroyed the moment a reporter says "thanks" — `crewdeck:priority-high`,
`crewdeck:task-CRE-XXXX` and friends would all disappear.

So the label set is: **every label on the mirror that the public repo could not
have produced**, plus the public issue's labels that exist on the target, plus
the tracker label. The public repo owns its own label vocabulary and nothing
else. Removing `bug` publicly does remove it from the mirror; `crewdeck:*`
labels are never touched. Preserved labels are listed in the run annotations.

Labels that don't exist on the target repo are skipped and logged rather than
failing the run — applying an unknown label is a hard API error. `bug`,
`enhancement`, `question` and `documentation`, the four the issue templates
apply, already exist on `cloudnnj/crewdeck`.

**State** is only pushed on `opened`, `closed`, `reopened` and manual runs. If
the team closes the internal copy while the public issue is still open, a later
customer comment won't reopen it. `state_reason` is whitelisted to the values
the API is known to accept; an unrecognised one is dropped with a notice rather
than 422-ing and taking the whole reconcile down.

### How the link is tracked

Two markers, no state file and no database:

- `<!-- crewdeck-mirror-target: N -->` in the public back-link comment — the
  primary lookup, a direct API read that is immediately consistent.
- `<!-- crewdeck-mirror-source: owner/repo#N -->` in the mirrored body — the
  fallback, found by scanning issues carrying the tracker label. Covers the
  case where a run created the mirror but died before back-linking.

Deliberately **not** the search API: its index is eventually consistent, so an
issue edited seconds after being opened could be missed and mirrored twice.

Individual comments carry `<!-- crewdeck-mirror-comment: <id> -->`, which is
what makes comment forwarding converge instead of duplicating.

Markers are always matched **with their closing `-->`**. Without it the marker
for issue #7 is a substring of the marker for issue #70, and a lookup would
cheerfully resolve to the wrong mirror.

---

## Security notes

This repo is public, so issue titles, bodies and comments are attacker-
controlled input, handled in a job that holds a token to a private repo.

- Untrusted fields are **never** interpolated into a `run:` block. They are
  read from the API inside the script and passed around as files and jq
  arguments, so there is no script-injection surface via a crafted title.
- Job permissions are the minimum: `contents: read`, `issues: write` on the
  public side only.
- The App token is scoped to a single repository and Issues only.
- `persist-credentials: false` on checkout, so no token is left in the git
  config of a checkout that runs untrusted-adjacent content.
- The back-link comment is posted with `GITHUB_TOKEN`. Events raised by
  `GITHUB_TOKEN` cannot trigger workflows, so there is no feedback loop. Bot
  comments are filtered as well, as a second line of defence.
- Nothing from the private repo is ever written to the public repo — the
  back-link comment contains a mirror issue number and no other internal data.

### Marker spoofing

The tracking markers are the workflow's only source of truth about which
private issue belongs to which public one, and they live in text a customer
controls. Two defences, both covered by tests in the dry-run harness:

- **Forged back-link.** Anyone can post `<!-- crewdeck-mirror-target: 123 -->`
  on a public issue. Left unchecked, the next sync would treat internal issue
  #123 as the mirror and overwrite its title, body, labels and state — a write
  primitive into the private tracker from a public comment box. The lookup
  therefore only reads comments authored by `github-actions[bot]`, which is the
  identity `GITHUB_TOKEN` posts under and which no external user can assume.
- **Forged source marker.** A customer can put
  `<!-- crewdeck-mirror-source: owner/repo#99 -->` in their issue body, which
  gets copied verbatim into the private repo and would make the fallback lookup
  for issue #99 land on their mirror. Before copying, the hyphen after
  `crewdeck-mirror` in untrusted text is swapped for a non-breaking hyphen
  (U+2011): visually identical for anyone reading the issue, no longer an exact
  match for the lookups.

## Troubleshooting

**`Resource not accessible by integration`** — the App isn't installed on the
target repo, or lacks Issues: Read and write. Re-check step 2.

**`Could not resolve to a Repository`** — `MIRROR_REPO` points somewhere the
App installation can't see. The `repositories:` input in the workflow is
derived from that variable, so the two always have to agree.

**A duplicate mirror appeared** — the back-link comment was deleted from the
public issue and the tracker label was removed from the private copy, leaving
nothing to match on. Delete the duplicate and re-run `workflow_dispatch`.

**An issue didn't mirror** — check the run in the Actions tab. `workflow_dispatch`
with the issue number re-syncs it; that path is safe to run at any time.
