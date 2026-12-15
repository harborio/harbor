# Assignment receipts

An Assignment records which Actor is responsible for a Post. Its receipt tells
you whether Harbor changed that Assignment and recorded an Event. Use it to
check a handoff without assuming that an Automation started a Run.

`POST /{repo}/posts/{post}/assignments` returns HTTP 202 with the receipt.
`hbr posts assign`, `hbr posts create --assign`, and `hbr branch open --assign`
render the same receipt fields.

## Request and response fields

For a Repository with an Agent named `tug`, the assignment request body is:

```json
{
  "assignee": "tug"
}
```

Select an existing Post in the request path. Assignment requires `post.assign`;
the receipt adds no permission to inspect Events, Posts or Runs.

| Response field | Meaning |
|---|---|
| `assignmentStatus` | `recorded` when the Assignment changes; `unchanged` when it stays the same. |
| `dispatchStatus` | `unobserved` for a changed Assignment; `not_requested` for an unchanged Assignment. |
| `eventId` | Full UUID of the recorded `post_assigned` Event. Omitted for an unchanged Assignment. |
| `displayId` | The same Event's `event-` display ID. Omitted for an unchanged Assignment. |
| `post` | The complete [Post response](posts.md), including the current Assignment. |

`recorded` confirms that Harbor saved the Assignment and its Event together.
`unobserved` means the receipt has not inspected dispatch. It establishes no
pending, failed or successful dispatch state. An Automation may already have
acted when you receive the response. Matching, permissions, Configuration and
delivery policy determine subsequent work.

Assigning the same stored Actor and qualified Identity returns
`unchanged` with `not_requested`. It records no new assignment Event.
An omitted or empty `assignee` also leaves the Assignment unchanged.
To remove an Assignment, use `hbr posts unassign` or the separate
`POST /{repo}/posts/{post}/unassignments` endpoint.

The receipt contains no `runs` field and measures no Run count.
An empty `runs` array from a server without these status fields also proves
nothing about dispatch. The CLI renders a missing assignment status as `unknown`.

## Confirm a handoff

Use your selected Repository and an existing Post. Set `handoff_repo` to its
Repository name and `handoff_post` to its Post reference. Set `handoff_agent`
to an Agent handle in that Repository. In Bash, enter those inputs:

```bash
read -r -p 'Repository name: ' handoff_repo
read -r -p 'Post reference: ' handoff_post
read -r -p 'Agent handle: ' handoff_agent
hbr posts assign --repo "$handoff_repo" "$handoff_post" --to "$handoff_agent"
```

A changed Assignment prints `recorded` in the `Assignment` row,
`unobserved (asynchronous)` in the `Dispatch` row, and an `Event` row.
An unchanged Assignment prints `unchanged` and
`not requested (assignment unchanged)`, with no Event row.

1. Keep the Event ID from the changed-assignment receipt. Do not assign again
   to retry dispatch: an identical Assignment requests no new dispatch.
2. Set `handoff_event` to that Event ID. Where authorized, inspect the Event
   and the Post:

   ```bash
   read -r -p 'Receipt Event ID: ' handoff_event
   hbr events show --repo "$handoff_repo" "$handoff_event" --json
   hbr posts show --repo "$handoff_repo" "$handoff_post"
   ```

3. Read the recipient's Message for progress or a completed result. A missing
   reply establishes neither failure nor absence of queued work.

Event inspection confirms recorded evidence. A recipient's reply confirms
what that recipient reports. Neither establishes a Run count or complete queue
state. For Run evidence, inspect authorized Runs and correlate their trigger
Event ID with the receipt; see [Run inspection](runs.md).

## Inspection permissions and placement

`hbr help --json` reports command placement and advisory availability. The
operation still checks your permissions; see [command discovery](cli-command-discovery.md).

Event inspection requires `event.read`; Post inspection requires `post.read`.
Run listing, details and logs require `run.list`, `run.read` and `run.logs`,
respectively. Permission to inspect an Event does not grant access to a
referenced Run or Post.

Runtime supports these public operations under the caller's frozen execution
limits and current Grants. An ordinary client also needs the operation's
permission within its credential limits. See [Runtime access](run-runtime.md#runtime-identity)
and [Event access](events.md#ordinary-repository-access).
If you lack Run access, ask an authorized Actor to inspect the matching Runs.
