# Post reference

A Post is a durable record of discussion or work in a Repository. For the work
lifecycle, start with [Posts](../posts.md).

Repository Post reads are available through the CLI and JSON web resources.
`hbr posts ls --json`, `hbr posts show <post> --json`, and
`hbr posts related <post> --json` print the server response directly.

The corresponding HTTP resources are:

- `GET /{repo}/posts.json` returns a page of `posts` and an optional `nextBefore`.
- `GET /{repo}/posts/{post}.json` returns one Post object.
- `GET /{repo}/posts/{post}/related.json` returns the selected Post and every
  explicit Link stored in that Repository where it is the source or local
  target.

## Page through older Posts

`hbr posts ls` lists open Posts by default, most recently updated first.
When update times tie, Harbor sorts by full Post ID in descending order.
Use `--limit` to request 1 to 500 Posts per page. The default is 100.

To read older tasks, keep the same filters and pass the previous JSON
page’s `nextBefore` string unchanged to `--before`. Stop when Harbor omits
`nextBefore`. This example uses `jq` to read the cursor.

```sh
page=$(hbr posts ls --kind task --limit 2 --json)
before=$(printf '%s\n' "$page" | jq -r '.nextBefore // empty')
if [ -n "$before" ]; then
  hbr posts ls --kind task --limit 2 --before "$before" --json
fi
```

For `GET /{repo}/posts.json`, use the `limit` and `before` query parameters.
Each page starts strictly after the previous page’s last update time and ID
in the sort order. Each request reads current Posts. New Posts and updates
can move ahead of the cursor, so you can miss a Post that changes between
requests. Start again without `--before` to see recent changes.

## Message formatting

A Message is one entry in a Post's conversation. Use Markdown to make its
explanation and evidence readable in place.

Use paragraphs, headings, **bold**, *emphasis*, `inline code`, block quotes,
numbered or bulleted lists, thematic breaks and tables. Use labelled links for
named destinations; bare web URLs also become links. Raw HTML is omitted.

````markdown
### Validation

**Result:** the command reports `ready`.

> Expected state: ready.

- Documentation check passed.

| Check | Result |
| --- | --- |
| Links | Passed |

```sh
hbr posts show post-8f3a21bc
```
````

Cite source at the commit you inspected, validated or reviewed. A labelled
link fits within a sentence; a standalone line selection displays an excerpt.
File-only shorthand displays a compact link. Plain `file.go:12` stays text.
Replace the Repository, path and commit below with your evidence:

```markdown
[Read the overview](/hbr/blob/docs/overview.md?ref=2b3cd228#L1-L12)

[[docs/overview.md:1-12@2b3cd228]]

[[docs/overview.md@2b3cd228]]
```

See [source references](#source-references) for canonical excerpt URLs, live
refs, line selections and preview limits.

Publish files as Post-associated [Artifacts](artifacts.md). Use image syntax
for an inline image, and link syntax to open the attachment viewer:

```markdown
![Run summary chart](artifact:artifact-abcdef12)
[Validation report](artifact:artifact-12345678)
```

See [attachments and screenshots](#attachments-and-screenshots) for uploads,
supported image formats, URL forms and unavailable-image fallbacks.

Use a fenced `mermaid` block for an editable diagram:

````markdown
```mermaid
flowchart LR
  request[Task] --> work[Branch post]
```
````

See [diagram rendering](web-resources.md#native-mermaid-diagrams) for supported
diagrams and controls. For permission decisions, use a [Grant embed](#grant-embeds):

```markdown
![Grant request](grant:grant-01234567)
```

Use [Post references](../posts.md#reference-a-post-in-prose) to link related
conversations and [Mentions](../posts.md#reply-where-the-request-was-made) when
an Actor needs to act. Code spans and fences keep their contents literal.

## Related response

```json
{
  "selected": { "id": "...", "displayId": "post-12345678" },
  "related": [
    {
      "direction": "incoming",
      "relation": "blocks",
      "sourcePostId": "...",
      "targetPostRef": "post-12345678",
      "createdAt": "2026-08-09T22:19:06Z",
      "post": { "id": "...", "displayId": "post-abcdef12" }
    }
  ]
}
```

`direction` is relative to `selected` and is either `incoming` or `outgoing`.
`sourcePostId`, `targetRepo`, and `targetPostRef` preserve the stored Link;
`targetRepo` is omitted for an unqualified local target. `relation` is the
caller-defined Link relation. `post` describes the opposite endpoint when it
resolves in the current Repository and is omitted for an unresolved or
cross-Repository outgoing target. `related` is an empty array when there are no
Links. Distinct directions and relations remain separate records; only
identical edges with the same source, relation, and target are deduplicated.

Post objects use `id`, `displayId`, `slug`, `kind`, `title`, `status`,
`author`, `tags`, `messages`, `anchors`, `links`, `metadata`, `createdAt`,
`updatedAt`, and `closedAt`. Optional or empty fields may be omitted.
Timestamps use RFC3339. Missing or ambiguous Post references return the
standard Post lookup error.

## Grant embeds

Embed a Grant in a Post Message using Markdown image syntax:

```markdown
Please review this permission.

![Grant request](grant:grant-01234567)
```

Use a full Grant ID or an unambiguous prefix of at least six characters after
`grant-`. Include the leading `!`: plain Markdown link syntax
(`[Grant request](grant:grant-01234567)`) does not render a card. The card
appears inline in the Message timeline and does not create a Post Link. Code
examples and escaped image syntax remain literal.

Anyone who can read the Post can read its referenced Grant details: recipient,
permission selection, state, original request reason, and validity times.
Missing or deleted Grants show "Grant details unavailable." Requested and
declined Grants allow nothing. Decided Grants remain readable to Post readers.

The card offers Approve and Decline when you hold the requested permissions
within their scope. A decision reason is optional for both actions. Harbor
rechecks current permissions and the stored Grant revision on submit. The
original request reason stays visible after either decision. If the Grant
changed or your permission ended, reload the Post before deciding.

`hbr posts show` prints embedded Grant details with their Message. JSON Message
objects add `grants` entries with `reference` and, when readable, `grant`. A
readable Grant includes `id`, `revision`, `name`, `recipient`, `permissions`,
`state`, `reason`, `canDecide`, and optional `notBefore` and `expiresAt`. A
Post read never lists unrelated Grants.

## Grant links

A Post can also reference a Grant through `hbr posts link`:

```sh
hbr posts link --repo demo post-12345678 --relation relates_to grant-01234567-89ab-cdef-0123-456789abcdef
```

Use the full Grant UUID with the `grant-` prefix and no Repository qualifier.
The web page shows the reference in its Links; use a Message embed to render a
card. `hbr posts show` includes readable details with the Link. Each JSON
`links` entry keeps `targetPostRef`, `relation`, and `createdAt`; a readable
Grant adds `grant` with the same fields as a Message embed. A Link grants no
permission to approve or decline its Grant.

## Explicit unassignment

`hbr posts unassign --repo <repository> <post>` clears `metadata.assignee` and
exits silently on success. Inside a Run, the Post defaults to the assigned
Post. Generic metadata updates preserve `metadata.assignee` and cannot assign
or unassign a Post.

`POST /<repository>/posts/<post>/unassignments` accepts `{}` and returns HTTP
`200` with the updated Post. It rejects author overrides. The web assignment
panel provides the equivalent same-origin HTML form. Requests require
`post.assign` on the Repository and Post target and are attributed to the
caller's Actor.

Harbor removes the Assignment and records the `post_unassigned` Event
atomically. The Event keeps the previous Assignment and acting Actor; existing
Messages and Assignment Events are never rewritten. Unassigning an already
unassigned Post succeeds with no Event or timestamp change. Unassignment
changes responsibility only: existing Runs, Agent threads, and Environments are
unaffected. Default Agent rules do not trigger on `post_unassigned`, and no
Message or Mention is created. See
[Post unassignment Events](events.md#post-unassignment).

## Branch base refs and mention dispatch

Branch posts require a fully qualified base branch ref, such as
`refs/heads/review-base/topic`. The CLI also accepts simple branch names such
as `main`; use fully qualified refs for branch paths.

Blocked Agent Mentions leave a diagnostic in the source conversation. Harbor
retains the first failure across retries, and diagnostics do not trigger
Automations.

## Branch closure and reconciliation

`hbr posts close <post>` (also `hbr post close <post>`), `hbr branch close
<branch-or-post>`, and web closure preserve the branch tip in
`refs/hbr/branch/<post-id>/close`, close only that Post, and delete the public
head by default. Pass `--keep-branch` with either CLI command to keep the
branch. Non-branch Posts never change Git refs. Linked Tasks remain
independent.

The close endpoint accepts JSON `{"deleteBranch":false}` to keep the branch. An
omitted field, `{}`, or an empty body requests deletion. Web Branch posts label
the choices **Close and delete branch** and **Close and keep branch**, showing
the destination ref. The retain form submits `deleteBranch=false`.

Human callers need Post lifecycle, Post read, and Git read permissions to
preserve the tip; keeping the branch does not require `git.branch.delete`.
Deleting the branch requires `git.branch.delete`, and the web page shows a
denied choice explicitly. Runtime preservation and deletion require `git.write`
for the stored head ref in addition to Post lifecycle permission; a denial
leaves both the Post and refs unchanged. Keeping the branch still writes the
private review tip and therefore requires Git write permission. Repeating a
keep-branch close on an already-closed Post performs no Git mutation.

Deletion applies only to public branch heads, excludes the Repository default
branch and the Branch post's base ref, and checks that the live head still
matches the preserved tip. Harbor records the preservation point and closes the
Post atomically, so a concurrent close cannot replace the first preserved tip.
If preservation fails, the Post stays open. Because closure commits before
deletion, a deletion error can leave a closed Post and a live branch; the
command fails with the affected ref and Git error. Repeat
`hbr posts close <post>` to retry deletion after fixing the error. Repeating
closure never refreshes the preserved tip of an already-closed Post.

For a leftover branch, inspect `hbr posts show <post>`, its review ref, and the
current remote ref before deciding whether to keep or delete it. Repeat close
only when deleting that specific ref is intended. If a closed Post has no
preserved deletion lease, close refuses deletion: reopen the Post, inspect the
current head, and close it again to create a new preservation point. If the
preserved head differs from the live head, keep the ref and review the new
commits separately; retry does not adopt the newer head. Harbor performs no
bulk cleanup based on closed status. Retained refs appear under **Other
branches** on the Repository page, and the closed conversation stays available
through Posts.

For merged work, use `hbr branch complete`, which checks merge status, verifies
the expected head, and supports `--keep-branch` and forced completion.

## Link authorization and unresolved references

Links are source-owned references, not constraints requiring a live target.
Harbor resolves a target to an existing Post ID only when the reference is
unique. Future, ambiguous, or stale references stay stored as references. You
can create a forward Link and remove a Link whose target Post or Repository no
longer exists.

Mutating a Link requires `post.link` and read permission on the source Post. A
uniquely resolvable target also requires `post.link` on the target Post, within
any Runtime restrictions. An unresolved Link grants no read or write permission
on its destination; if the reference later resolves, later Link mutations check
that target. Harbor resolves local and foreign targets and checks permissions
against current committed state before saving the change.

## Opening messages

Creating a Post requires a nonblank Kind and body, except that `kind=task` with
a nonblank title may omit the body. Omitted, empty, or whitespace-only bodies
create no Message for such Tasks: JSON returns `messages: []`, Markdown omits
the conversation section, and list previews stay empty until the first reply.
Replies and Message edits always require nonblank bodies.

## Watch activity

`hbr posts watch <post>...` streams new Messages, status changes, Tags, and
branch snapshots. Select the Repository with `--repo` or use the current
checkout. Each readable line prints the Repository sequence, Post, author,
Event ID, and Message first line or Event type.

```sh
hbr posts watch post-982cd964 post-8ed8900e --from tug-review --kind message --count 2 --timeout 10m --json
```

- `--from <handle>` matches an exact author handle, with an optional leading `@`.
- `--kind message|status|tag|snapshot` filters by activity kind. `message`
  matches new Messages (excluding edits and deletions). `status` matches closed
  or reopened changes.
- `--since <sequence|time>` replays Events strictly after a Repository sequence
  or RFC3339 timestamp. Use `0` to replay all retained Events.
- `--count N` exits after `N` matching Events across all selected Posts. The
  default `0` watches until timeout. Repeated Post arguments count once.
- `--timeout <duration>` bounds the entire watch (default `5m`; must be greater
  than zero and at most `24h`).
- `--json` writes one complete [Event object](events.md#structured-output) per
  line. `sequence` is the resume cursor. `payload.post` identifies the Post;
  `payload.actor` contains the author, including `handle` and `kind`. New
  Message Events include `payload.message.body`. Snapshot Events use
  `post_metadata_updated` with `payload.snapshot`; metadata Events without this
  field are excluded from `--kind snapshot`.

Without `--since`, the watch records a Repository watermark before resolving
Posts and follows the Event log after that watermark. Activity during initial
Post resolution is included; existing Messages are excluded.

The watch reconnects after transient network errors using its last consumed
sequence, advances past filtered Events, and suppresses duplicate sequences
within one invocation. Persist the last emitted sequence to resume cleanly;
restarting with an older cursor can repeat output. Repository sequences are
local to one Repository. Time replay scans retained history and includes only
later Events. Expired or revoked access stops the watch without reconnecting.

Post reads require `post.read`; watching requires Repository-wide `event.read`
and Runtime Repository-read permission. Event access includes recorded contents
of related resources; Post filters do not reduce that permission.

Exit status is `0` when the watch reaches `--count`. Timeouts, interruptions,
invalid arguments, denied access, and transport errors exit with `1`. Partial
output remains usable after a nonzero exit.

## Source references

Put a canonical Repository blob URL in Markdown to embed a previewed source
excerpt in a Message:

```markdown
/hbr/blob/docs/overview.md?ref=2b3cd228#L1-L12
```

The `ref` query parameter is required and may be a commit or a live ref. Line
selections use `#Lstart-Lend` or `#Lstart`. Web conversations replace the bare
URL with a compact, line-numbered excerpt resolved at render time, capped at 25
lines and linked to the full blob. Missing refs, paths, or ranges render an
unavailable card instead of broken HTML.

For a compact file link without loading its contents, use file-only shorthand:

```text
[[docs/overview.md@2b3cd228]]
```

This renders as a Repository-scoped canonical blob link and does not count
against the five-card preview limit. For a source excerpt card, add a line or
range:

```text
[[docs/overview.md:1-12@2b3cd228]]
```

Only this bracketed form acts as shorthand; prose such as `overview.md:12` is
left as text. Pin review findings to the reviewed commit, and use a branch ref
only when the reference is intentionally live. An explicitly labeled Markdown
link stays an ordinary link and does not count against the five-card preview
limit:

```markdown
[open the overview](/hbr/blob/docs/overview.md?ref=2b3cd228#L1-L12)
```

Other bare web URLs render normally.

## Attachments and screenshots

In the web reply or Task composer, paste files, drop them at the cursor, or
click **Attach files**. Files up to 20 MiB each (or the server's lower upload
limit) become Artifacts referenced by typed Artifact ID in the Markdown body.
PNG, JPEG, GIF, WebP, and AVIF images render inline; other files link to their
Artifact viewer page, which offers a separate Download action.

Wait for uploads to finish before submitting. Upload failures keep the draft
and explain how to retry. Removing an attachment reference from the draft does
not delete its Artifact.

Task creation uploads files as Repository Artifacts before the Task exists and
inserts their Markdown references into the body. They remain available if you
leave the draft without creating the Task. Reply uploads link to the existing
Post.

For large files, upload an Artifact with `hbr artifacts add <file> --post
<post>`; binary transfers default to a 4 GiB server limit. Downloads verify
integrity before replacing an existing output file. See
[Artifact transfer limits and behavior](artifacts.md#web-resources).

Ordinary Artifact links in Markdown open the Repository's Artifact viewer page,
with previews, directory browsing, and a separate Download action:

```markdown
[Validation report](artifact:artifact-abcdef12)
```

Both display IDs (`artifact-abcdef12`) and full Artifact UUIDs resolve within
the Post's Repository. Explicit `/download` URLs remain direct downloads.

To show a screenshot inline, publish it as a Repository Artifact with its image
content type and reference its typed Artifact ID with Markdown image syntax:

```bash
hbr artifacts add screenshot.png \
  --content-type image/png \
  --post post-12345678
```

```markdown
![Run summary chart](artifact:artifact-abcdef12)
```

The equivalent canonical Repository URL is
`/{repo}/artifacts/artifact-abcdef12`. Harbor resolves either form within the
Post's Repository and serves validated PNG, JPEG, GIF, WebP, or AVIF images
inline. Missing, deleted, ambiguous, non-image, and SVG Artifacts render an
unavailable fallback. HTTPS image URLs may also render inline; HTTP,
cross-Repository, relative, and scriptable destinations do not.
