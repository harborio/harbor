# Event command output

An Event is a durable record that something happened in a Repository, such as
a push, a new Message, or a finished Run. `hbr events` inspects the Repository
Event log. Select a Repository with `--repo <name>` or use the current
checkout. `ls` and `tail` print compact tables by default; `show` prints
readable details.

## Ordinary Repository access

Signed-in callers need an explicit Repository-wide `event.read` Grant.
Repository content access, account administrator status, and `git.read` do not
imply `event.read`. Current account and Group permissions must allow it.
Bounded personal and service tokens must also include it in their saved
limits; live CLI sessions follow current permissions without stored operation
limits. The `events` bounded-token capability adds `event.read` to content
reads; issuing it does not grant account permissions.

Ordinary `GET` and `HEAD` requests use `/demo/events.json` and
`/demo/events/<event>.json`; `.html` selects an escaped HTML table with record
inspection. Authorized callers receive the complete recorded Event, using the
same representation as Operator and authorized Runtime inspection.

`event.read` grants access to historical Event contents: Actor attribution,
subjects, contexts, payloads, snapshots, and recorded request metadata
(including client addresses and user agents). Review that scope before
granting it. References and snapshots can describe objects or Actors in other
Repositories; inspecting those recorded Event fields requires no separate read
Grant on the referenced object. Reading the current object through its own
endpoint still requires that endpoint's independent permissions and credential
limits. Event access stays limited to the Repository selected by the Grant.

Ordinary `ls` and `tail` accept the same type, Actor, subject, context, limit,
and sequence filters as Operator inspection. Subject and context IDs match
recorded values; Post subjects also accept display IDs, or short IDs with
`--subject-type post`. Context filters return each Event once even when
several contexts match. API requests default to ascending durable sequences, with
`nextSequence` as the continuation cursor and `latestSequence` as the observed
watermark. Empty filtered pages advance to that watermark. `tail` uses bounded
`follow=true` long polls, rechecking credential validity and current
permissions while waiting and before returning a response. Revocation, expiry,
or membership removal ends a waiting poll with HTTP `403`, and the CLI stops
without retrying.

Post conversation and overview live streams keep their own admission and
projection rules.

## Structured output

- `hbr events ls --json` returns one object with `events` (an empty array when
  nothing matches) and `latestSequence` (the Repository's latest Event
  sequence, including Events outside the selected filters). History pages include
  `nextBefore` when another request is available. Ascending pages include
  `nextSequence` for incremental reads.
- `hbr events show [event] --json` returns one complete Event object. Omitting
  the Event uses `HBR_EVENT_ID`, including inside a Run.
- `hbr events tail --json` writes one compact Event object followed by a
  newline (JSONL) as soon as each polled Event arrives. Empty polls write no
  output. Newlines inside strings are escaped so each record occupies one
  line.

Structured output contains no table headers, color codes, or status messages.
Errors go to stderr and exit nonzero. Output write failures stop the command.

Event objects contain `id`, `displayId`, `sequence`, `type`, `version`, and
`createdAt`. Available optional fields include `actor` (the recorded versioned
Identity and Scope), `actorType`, `identityId`, `actorName`, `actorSnapshot`,
`subjectType`, `subjectId`, `subjectSnapshot`, `causeEventId`,
`correlationId`, `source`, `requestId`, `remoteAddr`, `userAgent`, `refName`,
`oldOid`, `newOid`, `payload`, and `contexts`. Each context has `role`,
`contextType`, and `contextId`. Full IDs and timestamp strings are preserved.
Snapshot and payload numbers are emitted without floating-point conversion;
downstream consumers should also preserve JSON numeric precision.

An empty list response looks like:

```json
{"events":[],"latestSequence":42,"nextSequence":42}
```

Inspect matching Events and extract a triggering payload:

```sh
hbr events ls --repo demo --type post_message_created --json |
  jq '.events[] | {id, type, createdAt}'
hbr events show event-12345678 --repo demo --json | jq '.payload'
hbr events show --json | jq '.subjectSnapshot'
```

Stream Events to a file or process each line as it arrives:

```sh
hbr events tail --repo demo --json > events.jsonl
hbr events tail --repo demo --type post_message_created --json |
  jq --unbuffered '{id, type, payload}'
hbr events tail --repo demo --after 42 --json
hbr events tail --repo demo --replay --json
```

## History pagination

`hbr events ls` returns the newest 50 matching Events, newest first.
Use `--limit 1..500` to choose a page size. The table ends at the last Event.
For older Events, repeat the command with the last row’s `Seq` value as
`--before`. Keep the same filters.

```sh
hbr events ls --repo demo --type post_message_created --limit 3
hbr events ls --repo demo --type post_message_created --limit 3 --before 42
hbr events ls --repo demo --type post_message_created --after 0 --json
```

`--before` selects sequences strictly below a positive sequence. `--after`
selects sequences strictly above a non-negative sequence, oldest first.
`--after 0` starts at the beginning. The two flags cannot be combined.
New Events arriving between history requests do not shift older pages.

For sequence-based collections, use exclusive `before` and `after` boundaries
and preserve filters across requests. JSON history pages return `nextBefore`;
ascending pages return `nextSequence`. Pass these values as `--before` or
`--after`. A full history page supplies a continuation; its next request can
be empty. A short history page omits `nextBefore` and ends traversal.
Other collections retain their documented pagination options.

The Event API accepts `order=desc` for the initial history page and `before`
for older pages. Its default order is ascending. `before` implies descending
order and rejects `after`, `order=asc`, and `follow=true`. `order=desc` also
rejects `after` and `follow=true`. `latestSequence` is an observation watermark,
not a history continuation.

## Filtering and tailing

`ls` and `tail` accept `--type`, `--actor`, `--subject-type`, `--subject`, and
`--limit` (default `50` per request). These filters apply to both table and
JSON output.

`tail` starts live-only by default: its initial request records the latest
Repository sequence and skips existing Events. `--replay` prints existing
matching Events before following new ones. `--after <sequence>` starts after
that sequence; `--after 0` includes existing Events. The cursor advances to
the highest returned Event sequence. Empty filtered pages advance using the
Repository watermark read before the query so excluded Events are not scanned
repeatedly.

Backlog pages drain immediately; then `tail` long polls
`events.json?follow=true` for up to five seconds using `nextSequence`. Local
writes wake waiting followers immediately, and the five-second bound catches
writes from other processes. Only committed writes wake followers; failed or
rolled-back writes produce no Events. Repository sequence numbers determine
ordering and replay.

Successful pages resume at `nextSequence` (the last returned sequence, or the
prior watermark on empty pages), never at a newer watermark that could skip
matching backlog. Transport failures and truncated responses retry from the
last completely decoded and printed page with exponential backoff from 100 ms
to five seconds. HTTP errors and invalid responses stop the command. Each page
is decoded before printing so a broken response never causes partial-page
duplicates. Output errors stop immediately, and Ctrl-C cancels pending HTTP
requests and retry waits. Text and JSONL output share the same follow
protocol.

## Post unassignment

`post_unassigned` records an explicit removal of Post responsibility. Its
subject is the Post; `actor` is the acting Actor, `post` is the resulting Post
snapshot without an assignee, and `previousAssignee` is the removed Assignment
metadata as stored. Absent Identity fields remain absent, unknown or
malformed historical fields stay intact, and numeric fields stay lossless in
live and replayed Events. The Event and metadata change commit atomically, so
live subscribers and replay receive the same record.

Unassigning an already unassigned Post succeeds with no Event or timestamp
change. Unassignment emits no Message or Mention Event and does not match
default Assignment, comment, or Mention Agent Triggers. You can explicitly
configure an Automation for `post_unassigned`.

Manual Automation Events carry an optional `post` snapshot when you run
`hbr auto run <automation> --post <post>`. Harbor resolves the Post and its
metadata after checking permissions; request bodies cannot supply that
snapshot. The Event stays an Automation-subject manual Event with a Post
context for Scope resolution and Agent prompts.

## Who performed an Event?

The `ACTOR` column shows recorded handles such as `@rhettg`. Automatic actions
show `Harbor`; local administration shows `Operator`. Historical records
without a handle show a short Actor ID or the recorded name. Existing records
keep their original attribution.

The `SUBJECT` column shows recorded resource names, short branch names, or
typed short IDs. Snapshots keep names readable after a resource is deleted.
JSON and Event details preserve full IDs and structured snapshots.

Recorded attribution follows who acted:

- Repository creation and Git pushes name the authenticated caller.
  `ref_created`, `ref_updated`, and `repo_push` preserve the pusher's Identity
  and Scope.
- Configuration application and the template resources it creates name
  `Harbor`, acting within the Repository's Configuration permissions.
- Automatic default Grants, dispatch, and Run lifecycle Events name `Harbor`.
  Operations inside a Run name its configured Actor and use its execution
  permissions.

Inspect an Event's details to see what triggered it:

```bash
hbr events show <event>
```

For example, creating a Repository records `repository_created` attributed to
you; its template Configuration Events name `Harbor` and link back to that
creation Event. A later push records `ref_updated` and `repo_push` attributed
to you; Configuration applied from that push names `Harbor` and sets `Cause
Event` to the ref Event.

Repository removal and restoration record `repository_lifecycle_changed`.
Its payload includes the Repository name and storage identity, lifecycle state,
revision and progress. Failed shutdown remains `removing`; verified shutdown
records `removed`. After restore, inspect these Events in the retained history.

A cause explains why an action happened; it does not transfer the caller's
permissions to Configuration or a Run. Configuration retries preserve recorded
causes. System recovery without recorded evidence has no human cause, and
historical Events are never rewritten.

`config_resource_adopted` records a resource adopting from command ownership
to Configuration, including resource type, ID, name, declaration binding, and
owners.

`config_applied` records Configuration delivery. An unchanged Configuration
with no drift may be acknowledged without recording another Event.

Post Message Events record Message text in optional `payload.message.body`
(historical Events can omit it). Branch snapshot creation records
`post_metadata_updated` with optional `payload.snapshot` containing the
appended snapshot; other metadata changes omit that field.

## Repository Secret changes

Harbor records one `secret_changed` Event per successful Repository Secret
write. The subject is the Repository. Failed writes and host Secret changes
produce no Repository Event.

Match `operation` on `create`, `rotate` or `delete`. For example,
`trigger on secret_changed { operation == "rotate" }` selects every replacement,
even when the bytes are identical. The only other payload field is
`automationId` when an Automation made the change. Automations skip their
own changes by default.

Conditions cannot select a Secret by name. Event inspection, Run inputs and
webhooks omit the changed Secret's name, ID, kind, revision and value.
Runs need separate [permission to use Secrets](../secrets.md#choose-an-owner-and-check-permissions).

## Grant changes

`grant_added`, `grant_updated`, `grant_requested`, `grant_approved`,
`grant_declined`, `grant_revoked`, and `grant_expired` have subject type
`grant` and the Grant ID as subject ID. `grant_added` records direct active
issuance by command or Configuration. `grant_updated` records a changed active
Grant or its permission selections. `grant_approved` records approval of a
Grant request. An unchanged Configuration apply records no Grant Event.

Their payload has `grant`, `state`, and `reason`. Top-level `reason` explains
the transition; `grant.reason` keeps the original request reason. The `grant`
snapshot includes `id`, `name`, `policy`, `recipient`, `askingRepository`,
`state`, `reason`, `notBefore`, `expiresAt`, `revision`, and `rules`.
`recipientDescription` and `permissionDescriptions` give readable names and
permission scopes resolved at delivery. Conditions can test fields such as
`grant.id` and `grant.state`. Snapshots describe the transition and grant no
permission.

For a Grant request, `grant.askingRepository` is the asking Repository's full
storage UUID, regardless of the Agent, User, or Repository receiving the
Grant. Share the request on your working Post with
`![Grant request](grant:grant-<id>)`. If you hold `post.create` in the target
Repository, you can open a Post there with the same embed; otherwise keep it
on your working Post. Requests appear in `hbr grants ls --requested`,
including same-Repository requests and host Secret requests. Creating a Grant
request does not start an Automation or open a Post automatically, and reading
a Grant embed gives no permission to approve or decline it.

Each transition appears in the target's owning Repository and the asking
Repository (once when both are the same Repository). For a server-owned
target, it appears only in the asking Repository. A Grant involving no
Repository records no Event; it remains visible in the server's permission
history and Grant commands.

Harbor enforces expiry at each use and publishes `grant_expired` on its next
reconciliation, including after restart. Delivery retries never create a
duplicate Event for the same transition.

## Submit an external Event

POST to `/{repository}/events/inbound/{source}.json` with a Service account
bearer token and `Content-Type: application/json`. The source name is a
Configuration binding of up to 64 ASCII characters. The Service account and
token must allow `event.submit` on that Repository. This grants no Event reads.

Send one uncompressed UTF-8 JSON object of at most 65,536 bytes, including
whitespace. Include exactly two fields. Use unique keys throughout the report.

- `delivery` identifies one report. Use 1 to 64 ASCII letters, digits, periods,
  underscores or hyphens, starting with a letter or digit. Case matters.
- `data` is a JSON object. Choose any fields without declaring a schema.
  Values can include objects, arrays, strings, numbers, booleans and null.
  Numbers must fit the range of a finite double. Conditions compare numbers
  at double precision. Send large IDs as strings for exact matches.
  Nest objects and arrays up to 32 levels, counting `data` as level one.

Harbor sets the type to `external`, identifies the authenticated Service
account and adds the configured `source` alongside `delivery` and `data`.
A field like `data.source` stays inside the sender's data. Harbor excludes
request headers and metadata. Matching Runs and readers with `event.read`
can see the full report. Omit credentials and private content. Treat all
sender data as untrusted input.

| HTTP status | Meaning |
| --- | --- |
| 201 | Harbor recorded the Event and returns `{"id":"<UUID>"}`. Run delivery happens separately. |
| 200 | The same Repository, source, account and delivery already recorded this report. Harbor returns the original ID without dispatching again. |
| 409 | The same delivery has different data. Check the sender's delivery IDs. |
| 400, 413 or 415 | Check the fields, size or media type. |
| 401 or 403 | Check the token, account type and permission. |
| 404 | Check the source name, enabled state and configured account. |

After a timeout or server error, retry with the same delivery and data.
Object key order and whitespace between fields can change. Preserve array
order and number spelling. Harbor checks access again. Changing tokens cannot
turn a retry into an approved Run. See the [build example](../events.md#receive-a-build-report).
