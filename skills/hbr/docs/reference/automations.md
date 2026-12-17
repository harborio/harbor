# Automation reference

An Automation is configured Harbor work. It defines what runs, when it runs,
what Repository state it uses, and what runtime settings it needs. See
[Automations](../automations.md) for the concept guide and
[Concurrency rules](concurrency-rules.md) for admission limits.

## Identity

Automations are repository-local named resources.

Fields:

- `id`: stable UUID-backed identifier.
- `display_id`: typed short ID, such as `automation-8f3a21bc`.
- `name`: repository-local user-facing name.
- `repository`: Repository name or storage identity.
- `enabled`: whether the Automation can match Events and create Runs.
- `created_at`: creation timestamp.
- `updated_at`: last configuration update timestamp.

Names are the primary CLI handle. Harbor also accepts full IDs and typed short
IDs.

Every Run acts as one Identity. An Agent Action acts as its Agent. A command
Automation selects its Identity with `run_as`:

| Value | Identity and permissions |
|---|---|
| `repository` | The Repository's current Grants; records show Harbor as the author |
| An Agent binding | That Agent's current Grants, bounded by the Repository grant |
| `caller` | The manual caller's current permissions in this Repository |
| Omitted | No Identity and no operations on Harbor |

An Agent Action sets no `run_as`. Harbor delivers Run inputs (including the
checkout and the Event's resource) without a Grant. Reading or changing Harbor
after delivery requires the selected Identity's permission.

`hbr automations add` accepts `--run-as repository`, `--run-as <agent>`,
`--run-as caller`, or `--no-run-as` to omit an Identity. In `.hbr`, `run_as`
has no default: write `run_as = repository` explicitly when intended.

Selecting or changing an Identity requires `identity.act` on that Identity,
including selecting an Agent on an Agent Action. Configuration apply checks
protected selections against the applying Actor (`config_apply` Run or caller
of `hbr config apply`).

`policies` lists Policies that narrow a Run's permissions; it grants no
permission. Omit `policies` to use the Identity's permissions, or set
`policies = []` to allow no Harbor operations. Admission freezes an upper
limit; current Grants and Policy restrictions can narrow access afterward, but
later Grants cannot widen an admitted Run's limit. The causing account is audit
provenance and supplies no permissions to the Run.

Widening `policies` requires `identity.act` on the selected Identity.
Configuration preview and push notices report Agents and Automations that gain
permissions.

A `caller` Automation has no Trigger. `hbr automations run` prompts for
confirmation in an interactive terminal; pass `--confirm-caller` in scripts.
The Run keeps the launching credential's limits and checks current Grants on
every operation. Its record and authored changes identify the caller.

`hbr automations show` prints current permissions. `hbr config check` shows the
Identity and declared permission sources; the server resolves live Grants and
the Repository grant. Grants name Agents and Policies, never Automations.

Automations declared in `.hbr` are file-managed. Their external name defaults
to the declaration binding, which is their stable Configuration identity. Set
optional `name` to use a different external name. See
[Identifiers and names](hbr-blocks.md#identifiers-and-names) for rename rules.

## Types

Automation type selects the work Harbor performs:

- `command`: run a shell command in a Repository workspace.
- `agent`: run a configured Agent in a Repository workspace.
- `quiesce_environment`: stop managed `keep-running` processes in one existing
  Environment from the Harbor control plane.
- `push-sync`: push configured refs to another Git remote.
- `mirror-refresh`: fetch refs from an upstream remote into a Mirror.

Command, Agent, and `quiesce_environment` Automations are user-defined. Push
Sync and Mirror refresh are built-in Automations managed through `hbr sync` and
`hbr repo mirror`.

## Triggers

An Automation has zero or more Triggers. Each Trigger subscribes to one or more
Event types and defines Conditions an Event must match to start a Run. Matching
any Trigger starts the Automation at most once per Event, even if multiple
Triggers match.

In `.hbr`, a Trigger declares its Event type with `on` and lists Conditions and
Trigger settings:

```hbr
trigger on post_assigned {
  assignee.identity == automation.agent.identity
}
```

See [Conditions](conditions.md) for subject types, predicates, named
Conditions, operators, and static checking.

An Automation with no Triggers runs only on demand. Any enabled Automation can
also be run manually regardless of its Triggers.

## Recurring checks

Use a `scheduled` Trigger to start work without a push or a Message.
This Automation checks a Go project every 15 minutes.

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image tools { source = "golang:1.25" }
  environment build { image = tools }
  automation check {
    enabled = true
    trigger on scheduled { every = 15m }
    action = command {
      environment = build
      command = ["go", "test", "./..."]
    }
  }
}
```

Declare one `scheduled` Trigger per Automation. Give it its own block.
You can add separate Triggers for other Events. Set `every` to a duration
of one or more whole minutes, such as `15m`, `1h` or `24h`.

Harbor counts intervals from midnight UTC on 1 January 1970.
Enabling this example at 10:07 UTC makes the first check due at 10:15 UTC.
Harbor checks at startup and every 30 seconds. A busy server can start work later.

After downtime, Harbor records only the latest missed time.
Restarting at 11:02 UTC records the 11:00 Event once, even across repeated restarts.
Harbor resumes delivery of Events it already recorded.
Changing the Automation starts the new definition at the next boundary.
Harbor skips undelivered Events from the old definition.
Disable the Automation or remove the Trigger to stop new Events.
Already admitted Runs keep their ordinary lifecycle.

Only the declaring Automation matches its scheduled Event. Harbor records
the Event as a system Actor without a causing User. It proceeds automatically
under the usual [Identity rules](#identity). A command without `run_as`
has no Harbor permissions.

By default, each Event can start a separate Run. Runs can overlap.
Use a [Concurrency rule](concurrency-rules.md) to limit active Runs.
To collect Events in a fixed window, combine `scope = automation` with
a positive `schedule.delay`. The window starts when Harbor records the
first Event. The interval keeps its original UTC boundaries.

Inspect the scheduled time, recording time and Event ID alongside the Runs.

```bash
hbr events ls --type scheduled --json |
  jq '.events[] | {id, createdAt, dueAt: .payload.dueAt, every: .payload.every}'
hbr runs ls
```

## Scoped scheduling

Select a typed Trigger subject with `scope`, and optionally delay work with
`schedule`:

```hbr
scope = branch

schedule {
  delay = 6h
}
```

Supported Scopes are `event` (default), `automation`, `repository`, `post`,
`artifact`, `branch`, `run`, and `agent_thread`. Every Trigger must provide the
selected subject.

Artifact Scope uses the immutable Artifact ID within the Repository.
The Events `artifact_created`, `artifact_deleted`, `artifact_unlinked` and
`artifact_link_deleted` supply that ID. Replacing an Artifact in a Post role
creates a new Artifact, so the Agent starts a separate conversation.

For a manual Run, pass a full Artifact ID or a unique display ID to a
saved Automation. You need `artifact.read` for the selected Artifact.

```sh
hbr auto add audit --agent tug --image base --scope artifact --on artifact_deleted -- 'Review {{ .Event.Payload.artifact.name }}'
hbr auto run audit --artifact artifact-12345678
```

With any Scope, `.Event.Payload.artifact` supplies `id`, `displayId`, `name`
and `sizeBytes` to prompt templates. Scope grants no permissions. Downloads
require the Agent's own read permission. After deletion, the Run can use
the metadata captured in the Event. The bytes are gone.

Scheduling fields:

- `delay`: optional non-negative fixed-window duration, defaulting to `0s`.

Harbor groups scoped work by `(Repository, Automation, resolved Scope)`. For
each identity, Harbor admits one active Run and keeps at most one latest
pending evaluation. Causes are durable Event links; low-water and high-water
sequences and the selected high-water Event remain inspectable. A `delay` is
fixed from the first cause rather than a trailing-edge debounce.

A Run captures the selected Event, Automation definition, causes, and typed
inputs. Harbor resolves mutable domain state once before the first attempt
and keeps it stable across retries; each attempt receives a fresh attempt
envelope. Terminal completion atomically promotes newer pending work. Retrying
conflicts while newer work is active or pending. A retry creates a new Event
while preserving the original Run and immutable Post, branch, and Repository
subjects.

Trigger settings:

- `include_self_events` (`includeSelfEvents` on the wire): whether this
  Automation can match Events caused by its own Runs. Defaults to `false`.

Event types:

- [`scheduled`](#recurring-checks) records the UTC time due (`dueAt`), interval (`every`), `automationId` and definition `revision`.
- [`external`](events.md#submit-an-external-event) records a report from an inbound source. Conditions can match `source`, `delivery` and sender-defined fields such as `data.incident.severity`.
- [`secret_changed`](events.md#repository-secret-changes) records a Repository Secret write.
- `repo_push`: Git push updated a ref that resolves to a commit.
- `ref_created`: Git ref created, including branches and tags.
- `ref_updated`: Existing Git ref points to a different object.
- `ref_deleted`: Git ref deleted.
- `post_created`: Post created.
- `post_metadata_updated`: Post metadata updated.
- `post_anchors_updated`: Post Anchors updated.
- `post_header_updated`: Post title or Kind updated.
- `post_closed`: Post closed.
- `post_reopened`: Post reopened.
- `post_assigned`: Post assigned.
- `post_tag_added`: Tag added to a Post.
- `post_tag_removed`: Tag removed from a Post.
- `post_link_added`: directed Post Link added.
- `post_link_removed`: directed Post Link removed.
- `post_message_created`: Post Message appended.
- `post_message_edited`: Post Message body revised.
- `post_reference_added`: resolved Post Message reference added.
- `post_reference_removed`: resolved Post Message reference removed.
- `post_actor_mentioned`: Actor transitioned from absent to mentioned in a
  Message. Handles inside Markdown inline code or fenced code blocks are
  ignored.
- [`run_result_set`](../events.md#start-work-when-a-run-saves-a-result): Harbor
  saves a Run's first result or changes its summary, Artifact ID or encoded
  metadata. An identical save produces no Event. Restoring an earlier result
  counts as a change. Each webhook attempt saves its start and outcome
  separately, including on retries.
- `run_lifecycle`: Run queued, started, or reached a terminal status (current
  status in `run.status`).
- `run_queued`: selects `run_lifecycle` Events with `run.status == "queued"`.
- `run_started`: selects `run_lifecycle` Events with `run.status == "running"`.
- `run_completed`: selects `run_lifecycle` Events with
  `run.status == "succeeded"`.
- `run_failed`: selects `run_lifecycle` Events with status `failed` or `dead`.
- `run_canceled`: selects `run_lifecycle` Events with
  `run.status == "canceled"`.

Run selectors preserve the canonical `run_lifecycle` Event type, ID, payload,
and causing Identity. Multiple matching Triggers on one Automation start one
Run per Event. Use Conditions to filter source Automations when observing Run
Events so observer Automations do not trigger each other in a loop.

Harbor rejects `post_message_deleted` because Messages have no delete
operation; observe Message edits with `post_message_edited`.

Other Event types:

- `agent_thread_created`, `agent_thread_resumed`, `agent_thread_retired`:
  persistent Agent thread lifecycle transitions.
- `agent_turn_completed`, `agent_turn_failed`, `agent_turn_canceled`: terminal
  provider turns on a persistent Agent thread, with final usage when available
  (distinct from the enclosing Run result).
- `agent_thread_compacted`: observed provider compaction on a persistent
  thread (`compaction.source` is `automatic` or `manual`).
- `config_applied`: Repository `.hbr` Configuration applied.
- `config_apply_failed`: Repository `.hbr` Configuration failed to apply.
- `automation_created`, `automation_updated`, `automation_deleted`: Automation
  created, updated, or deleted.
- `agent_created`, `agent_updated`, `agent_deleted`: Agent created, updated, or
  deleted.
- `environment_created`, `environment_updated`, `environment_deleted`:
  Environment configuration created, updated, or deleted.
- `environment_instance_created`, `environment_instance_started`,
  `environment_instance_stopped`, `environment_instance_deleted`: Environment
  created, started, stopped, or deleted.

Triggers decide whether an Event starts a Run; they do not select the Git
checkout. Workspace configuration selects the Git state.

On the wire, each Trigger carries:

- `event_type`: Event type materialized from `on` (a union produces one
  subscription per Event type).
- `match`: structured Event payload predicates compiled from Conditions.
- `includeSelfEvents`: self-event inclusion flag.

Match operators:

- `equals` / `notEquals`: field equals / does not equal the configured value.
- `in` / `notIn`: field equals / does not equal one of the listed values.
- `exists`: field is present (`true`) or absent (`false`).
- `contains` / `notContains`: array field contains / does not contain a
  matching element.

Every operator except `exists: false` requires the field to be present: a
missing field never satisfies a predicate, including negated ones.

Match values can be literals or Automation-relative selectors such as
`$automation.agent.id` and `$automation.agent.identityId`, resolved from the
Automation before matching. In `.hbr`, selectors are bare expressions such as
`automation.agent.identity` (full qualified Identity) and
`automation.agent.actor_id` (Repository Actor ID).

Example Trigger matching new Messages on Posts assigned to the Automation's
Agent:

```hbr
trigger on post_message_created {
  post.assignee.identity == automation.agent.identity
}
```

Compiled wire form:

```json
{
  "event_type": "post_message_created",
  "match": {
    "post.assignee.id": { "equals": "$automation.agent.identityId" }
  }
}
```

Example Trigger matching Mentions of the Agent:

```hbr
trigger on post_actor_mentioned {
  mentionedActor.identity == automation.agent.identity
}
```

Compiled wire form:

```json
{
  "event_type": "post_actor_mentioned",
  "match": {
    "mentionedActor.id": { "equals": "$automation.agent.identityId" }
  }
}
```

Event payloads use nested domain objects validated against Harbor's Event
schema. When a field is optional or present only "when known", guard it with
`exists` before relying on its value.

Common payload objects:

- `actor`: Actor that caused the Event.
- `post`: Post involved in the Event.
- `message`: Message involved in the Event.
- `assignee`: Actor assigned to a Post (`post_assigned`).
- `references`: parsed Message references, when available.
- `reference`: one resolved reference added or removed (`post_reference_added`,
  `post_reference_removed`).
- `mentionedActor`: newly mentioned Actor (`post_actor_mentioned`).
- `run`: Run involved in the Event.
- `automation`: Automation involved in the Event or associated with a Run.
- `config`: Repository Configuration apply state.
- `agent`: Agent involved in the Event.
- `environment`: Environment configuration involved in the Event.
- `environmentInstance`: Environment involved in the Event.

Top-level `actor` is always the Actor that caused the Event. Other Actor fields
keep their domain role, such as `message.author`, `message.editedBy`, or
`post.assignee`.

Post Message Events carry `post`, `message`, causing `actor`, and original
`message.author` for conversation-driven workflows. Reference Events emit only
for resolved references: a resolved `@handle` has `reference.kind == "actor"`
and `reference.targetId` set to the Actor ID. Unresolved handles stay in the
Message body without emitting reference Events.

Push Events carry `transition` with `before` and `after` targets, each naming
the ref, pushed object OID, and peeled commit OID when available.

`run_lifecycle` carries a compact `run` object with status, previous status,
retry linkage, reason, Trigger, checkout, and result fields when present.
Definition Events for Automations, Agents, and Environment configurations carry
compact snapshots of the changed resource. Environment lifecycle Events carry
compact Environment and Environment configuration snapshots. Configuration
apply Events carry source commit, config tree, profile version, status, and
diagnostics on failure.

Typical `repo_push` payload:

```json
{
  "transition": {
    "before": {
      "ref": "refs/heads/main",
      "objectOid": "0000000000000000000000000000000000000000",
      "commitOid": ""
    },
    "after": {
      "ref": "refs/heads/main",
      "objectOid": "1111111111111111111111111111111111111111",
      "commitOid": "1111111111111111111111111111111111111111"
    }
  }
}
```

`repo_push`, `ref_created`, `ref_updated` and `ref_deleted` Conditions can use
`ref.name`, `ref.ref`, `ref.objectOid` and `ref.commitOid`. These fields alias
`transition.after`. Conditions also accept the `ref`, `objectOid` and
`commitOid` fields under `transition.before` and `transition.after`.

The ref lifecycle Events describe every ref change, including tags targeting
trees or blobs. Creation has an all-zero previous object ID; deletion has an
all-zero new object ID. A missing or non-commit target has an empty `commitOid`.
Older ref lifecycle records can omit `transition`.

Lightweight and annotated commit tags both use the tagged commit for the
Action checkout. An annotated tag's `objectOid` identifies the tag object;
its `commitOid` identifies the peeled commit. Without a checkout override,
the Action uses that captured commit even if the tag later moves.

A deletion or non-commit target has no default checkout. An Action requiring
a checkout receives a blocked Run with a diagnostic. Set an explicit
`checkout { ref = "refs/heads/main" }` or `checkout { commit = "<commit>" }`
to select other code. `event.commit` remains unavailable for these Events.
Actions without a checkout, such as webhook delivery, can respond directly.

`repo_push` remains a separate Event for each changed ref whose nonzero
endpoints resolve to commits. It omits deletions and non-commit tags.
A ref lifecycle Trigger and a `repo_push` Trigger can therefore select
separate Events from the same push. Subscribe to one family for one execution.

To run work for new release tags, use a
[reusable Condition](../events.md#run-work-for-new-tags). To select one branch:

```hbr
trigger on repo_push {
  ref.name == "refs/heads/main"
}
```

Typical Post Message payload:

```json
{
  "actor": {
    "id": "actor-id",
    "handle": "admin",
    "kind": "user",
    "displayName": "Admin",
    "parents": []
  },
  "post": {
    "id": "post-id",
    "displayId": "post-12345678",
    "slug": "optional",
    "assignee": {
      "id": "assignee-actor-id",
      "handle": "coder",
      "kind": "agent",
      "displayName": "Coder"
    }
  },
  "message": {
    "id": "message-id",
    "displayId": "message-abcdef12",
    "author": {
      "id": "author-actor-id",
      "handle": "alice",
      "kind": "user",
      "displayName": "Alice"
    }
  },
  "references": []
}
```

Typical `run_lifecycle` payload:

```json
{
  "actor": {
    "id": "system",
    "kind": "system",
    "displayName": "Harbor"
  },
  "run": {
    "id": "run-id",
    "displayId": "run-abcdef12",
    "type": "automation.run",
    "repositoryStorageId": "repo-storage-id",
    "status": "failed",
    "previousStatus": "running",
    "reasonCode": "execution_failed",
    "reasonMessage": "command exited with status 1",
    "attempts": 1,
    "maxAttempts": 3,
    "automationId": "automation-id",
    "eventId": "event-id",
    "eventType": "post_assigned",
    "checkoutCommit": "1111111111111111111111111111111111111111",
    "workspaceRef": "refs/heads/hbr/coder/post-12345678/run-abcdef12",
    "lastError": "command exited with status 1",
    "resultSummary": "Tests failed.",
    "resultArtifactId": "artifact-id",
    "runAfter": "2026-06-22T12:00:00Z",
    "startedAt": "2026-06-22T12:01:00Z",
    "finishedAt": "2026-06-22T12:03:00Z",
    "createdAt": "2026-06-22T12:00:00Z",
    "updatedAt": "2026-06-22T12:03:00Z"
  },
  "automation": {
    "id": "automation-id"
  }
}
```

`run_lifecycle` for `running` includes `startedAt`; terminal Events include
`finishedAt`. Retry Runs include `run.retryOfRunId`. `automation` always
includes `automation.id` when the Run belongs to an Automation, and includes
`automation.name` and `automation.type` when the Run payload captured an
Automation snapshot.

Typical Configuration apply payload:

```json
{
  "actor": {
    "id": "system",
    "kind": "system",
    "displayName": "Harbor"
  },
  "config": {
    "sourceCommit": "1111111111111111111111111111111111111111",
    "configTreeOid": "2222222222222222222222222222222222222222",
    "profileVersion": "hbr/v1",
    "status": "failed",
    "appliedAt": "2026-06-22T12:00:00Z"
  },
  "diagnostics": "automation test_main: unknown environment go"
}
```

`config_apply_failed` includes `diagnostics` when details are available;
`config_applied` omits it.

Typical definition Event payloads:

```json
{
  "automation": {
    "id": "automation-id",
    "displayId": "automation-abcdef12",
    "name": "test_main",
    "enabled": true,
    "type": "command",
    "managedBy": "file",
    "sourceKey": ".hbr/automations.hbr:automation test_main",
    "triggers": [
      {
        "eventType": "repo_push",
        "ref": "",
        "includeSelfEvents": false
      }
    ],
    "maxAttempts": 1
  }
}
```

```json
{
  "agent": {
    "id": "agent-id",
    "identityId": "actor-id",
    "displayId": "agent-abcdef12",
    "name": "coder",
    "displayName": "Coder",
    "backend": "codex",
    "model": "gpt-5-codex",
    "managedBy": "file",
    "sourceKey": ".hbr/agents.hbr:agent coder"
  }
}
```

```json
{
  "environment": {
    "id": "environment-id",
    "displayId": "environment-abcdef12",
    "name": "go",
    "image": "golang:1.25",
    "managedBy": "file",
    "sourceKey": ".hbr/automations.hbr:environment go"
  }
}
```

Typical Environment lifecycle payload:

```json
{
  "actor": {
    "id": "system",
    "kind": "system",
    "displayName": "Harbor"
  },
  "environment": {
    "id": "environment-id",
    "name": "go",
    "image": "golang:1.25"
  },
  "environmentInstance": {
    "id": "instance-id",
    "displayId": "env-abcdef12",
    "repositoryStorageId": "repo-storage-id",
    "environmentId": "environment-id",
    "environmentName": "go",
    "image": "golang:1.25",
    "status": "running",
    "workspacePath": "/srv/hbr/repo-storage-id/environments/instance-id/workspace",
    "homePath": "/srv/hbr/repo-storage-id/environments/instance-id/home",
    "workspaceRef": "refs/heads/main",
    "containerId": "container-id",
    "containerName": "hbr-env-abcdef1234567890",
    "runtimeBackend": "docker",
    "ownerType": "manual",
    "ownerId": "",
    "scopeKind": "repository",
    "scopeId": "repo-storage-id",
    "actor": "actor-id",
    "instanceKey": "",
    "lastUsedAt": "2026-06-22T12:00:00Z",
    "createdAt": "2026-06-22T12:00:00Z",
    "updatedAt": "2026-06-22T12:01:00Z"
  }
}
```

`workspacePath` and `homePath` are host bookkeeping paths for the Environment
record. Durable Environment storage lives in the container writable layer (the
checkout at `HBR_WORKSPACE_PATH` and the Image `HOME`), not host bind mounts.

All four Environment lifecycle Events use these keys, with
`environmentInstance.status` reflecting the new state. Created Events typically
have an empty `containerId`; started Events include container identity; stopped
Events clear `containerId`; deleted Events clear both container identity fields
after cleanup.

Example Triggers:

```hbr
trigger on environment_instance_started {
  environment.name == "go"
  environmentInstance.workspaceRef == "refs/heads/main"
}
```

```hbr
trigger on environment_instance_deleted {
  environmentInstance.ownerType == "automation"
  environmentInstance.scopeKind == "event"
}
```

By default, Harbor excludes Actor-attributed Events caused by the same
Automation so an Automation does not recursively trigger on its own output.
Other Automations can still match those Events, even when sharing the same
Agent. Set `include_self_events = true` only when an Automation must react to
its own output.

Filter by Actor kind with a standard Condition:

```hbr
actor.kind in ["user", "integration"]
```

For manual Runs, `--ref` selects the Repository state to check out.

## Action

Action fields define what the Automation does.

Common fields:

- `type`: Automation type.
- `environment`: `.hbr` Environment configuration binding (or inline
  `environment { ... }` value).
- `environment_scope`: optional typed Scope override (`event`, `automation`,
  `repository`, `branch`, or `post`). Inherits the Automation's resolved Scope
  when omitted.
- `timeout`: maximum Run duration.
- `env`: explicit environment variables.
- `secrets`: Secret names mapped into the runtime.

Command fields:

- `command`: command and arguments to run.

Agent fields:

- `agent`: repository-local Agent binding, name, or ID.
- `prompt`: source-valued Event-specific prompt text in `.hbr` (inline text or
  `file("path")`).
- `prompt_template`: source-valued Go template in `.hbr` (inline text or
  `file("path")`).
- `agent_model`: optional model override.
- `post_result`: boolean, default `false`. When `true`, Harbor appends the
  final successful Run result to the target Post. When `false`, the result
  stays on the Run; the Agent uses `.Runtime.CommentCommand` to reply in the
  Post conversation.

The referenced Environment configuration provides the runtime Image and
optional runtime and workspace defaults. Environment lifecycle derives from the
resolved Scope and realization identity; set `environment_scope` only to
override the Automation Scope. The Automation Scope also selects its Agent
Actor and conversation. Event associations supply prompt context independently.

Common prompt template fields include `.Run.ShortID`, `.Automation.ID`,
`.Automation.Name`, `.Event.ID`, `.Event.Type`, `.Post.ID`, `.Message.ID`, and
`.Message.ShortID`. `.Post` is available for Post-related Events; `.Message` is
available for Post Message Events. See [Prompt templates](prompt-templates.md)
for the complete field reference.

For CLI-managed Automations, `hbr` accepts `--prompt-file` and
`--prompt-template-file`. In `.hbr`, use `prompt` and `prompt_template` with
inline strings or `file("path")`.

The `.hbr` Action block for Agent Automations is `agent_run { ... }`, with its
`agent` field referencing the `agent` resource block.

Configuration supports both named and inline Environment configurations.
CLI-managed Automations select an Image with `--image` or a named Environment
configuration with `--environment`.

### Sync target declaration

Declare push Sync under `repo { sync <binding> { ... } }`. A Sync target uses
the built-in `push-sync` Run type.

- `name`: display name; defaults to the binding.
- `direction`: `push` (the only supported value, and the default).
- `remote`: required Git remote URL.
- `credential`: optional Secret reference, as an identifier or string.
- `enabled`: boolean; defaults to `true`.
- `trigger on repo_push`: optional singleton. Omission or `trigger on manual`
  selects manual execution. Conditions and `schedule` are not supported on Sync
  target Triggers.
- `refspec`: one or more blocks, each with required string `source` and `dest`
  and optional boolean `force` (default `false`).

Corresponding commands are `hbr sync add`, `ls`, `show`, `run`, and `rm`.
`add` accepts `--remote`, `--secret`, `--trigger manual|repo_push`, repeated
`--push-ref source:destination`, `--disabled`, and `--repo`. Prefix a command
refspec with `+` to force it.

Create Mirrors with `hbr repo mirror <remote-url> --name <name>` (and optional
`--no-refresh`). Mirrors use the `mirror-refresh` Run type, inspect with
`hbr repo mirror status <repo>` or `ls`, and refresh with
`hbr repo mirror refresh <repo>`. Mirrors have no `.hbr` resource block.

See [Sync and Mirror](../sync-and-mirror.md) for setup, ref behavior, and
recovery.

### Configuration apply action

`config_apply {}` applies committed Configuration on the server without an
Environment. `paths` accepts only `[".hbr"]` (also the default). An optional
`checkout` block selects a `ref` or `commit`. See
[Configuration delivery](configuration-delivery.md#select-the-source) for
source selection and recovery.

### Local OCI output retention

An `oci_publish` Action can include `retention { keep = 2 }` (an empty block
defaults to `2`; omission disables cleanup). Retention keeps distinct
successful digests with one hour of grace for superseded or duplicate
publication references. See
[Published container images](oci-publications.md) for alias ownership,
lifecycle, and repair.

### Retention action

`retention {}` is a repository-scoped, fieldless Action running the same
retention operation as `POST /api/v1/repos/{repo}/retention/run`. Run result
metadata stores the structured retention outcome under `retention`, preserving
partial deletion or image-GC failure details across retries.

```hbr
repo {
  automation repository_cleanup {
    trigger on repo_push {
      ref.name == "refs/heads/main"
    }
    action = retention {}
  }
}
```

`retention {}` uses standard Automation Triggers, scheduling, retries,
self-event suppression, and concurrency admission without creating an
Environment or checking out a workspace.

## Workspace

Repository Automations execute against a workspace.

Workspace fields:

- `source`: where the checkout commit comes from.
- `ref`: explicit ref used by `automation.ref`, when configured.
- `workspaceRef`: initially selected branch ref for assigned Branch post Runs,
  when available.

Workspace sources:

- `event.ref`: Git ref and commit carried by the Event (natural for
  `repo_push`).
- `automation.ref`: Automation's configured workspace ref resolved at Run
  creation.
- `post.anchor`: for `post_assigned`, the assigned Post's first Git ref Anchor
  when present.
- `manual.ref`: ref supplied on an explicit manual Run request.
- `default_branch`: Repository default branch.

Runs without `workspaceRef` start on a detached checkout at the resolved
commit. Runs with `workspaceRef` check out that `refs/heads/...` branch.
Effective permissions govern Git writes.

Harbor derives `workspaceRef` from assigned Branch post metadata. Opening a
Branch post with `hbr branch open --name ...` records `metadata.branch.headRef`,
and assigned Branch post Automations check out that ref. Runs for other Posts
start detached and should open or assign a Branch post instead of editing refs
directly.

## Lifecycle

Automation lifecycle states:

- **Enabled**: matching Events can create Runs.
- **Disabled**: Configuration is retained, and matching Events do not create
  Runs.
- **Removed**: Automation is deleted from the Repository.

Disabling an Automation does not cancel queued or running Runs. Updating an
Automation affects future Runs only; existing Runs keep the configuration
snapshot captured at creation.

For durable Automations, the Run payload may store resource IDs so the runner
loads the current Agent or Environment configuration. For config-backed Runs
created with `hbr auto run --config`, Harbor stores the resolved Automation,
Agent, and Environment configuration snapshot directly in the Run payload. That
snapshot must match an existing approved Automation and does not create or
change it.

## Configuration syntax

Command Automation:

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image container_image { source = "golang:1.25" }
  environment go {
    image = container_image
  }

  automation test_main {
    enabled = true

    trigger on repo_push {
      ref.name == "refs/heads/main"
    }

    action = command {
      environment = go
      command     = ["go", "test", "./..."]
      timeout     = 10m
    }
  }
}
```

Agent Automation with a shared Condition:

```hbr
repo {
  condition assigned_to_my_agent on post_assigned {
    assignee.identity == automation.agent.identity
  }

  automation post_coder {
    trigger on post_assigned {
      assigned_to_my_agent
    }

    action = agent_run {
      agent           = coder
      environment     = assigned_tug_post
      prompt_template = file("./prompts/post-assigned.md")
      post_result     = true
      timeout         = 30m
    }
  }
}
```

See [The `.hbr` language](hbr-blocks.md) for syntax and
[Conditions](conditions.md) for the Condition language.

## CLI placement

```bash
hbr images add go --source golang:1.25
hbr automations add test --image go -- go test ./...
hbr automations run test --ref main --follow
hbr automations update test --image another-image
hbr automations update test --environment named-configuration
```

`--image` on `add` and `update` selects an existing Harbor Image by name or
full ID; unknown names are rejected. `--environment` selects a named
Environment configuration by name or ID. The two flags are mutually exclusive.
Runtime Actions require explicit placement; control-plane Actions cannot use
`--image`.

The API accepts `image` on Automation create and update (mutually exclusive
with `environment`). Harbor resolves the Image and writes an inline Environment
configuration and its owning Automation atomically, including concurrency
changes; validation errors roll back the entire request. Detail responses
expose `environmentOrigin` (`inline`), `environmentOwner`, and
`structuralPath` (`action.environment`) alongside the configuration ID.

For `image_publish`, create and config-run requests pass the publication
subject in `actionImage` (Harbor Image name or ID), which the server resolves
to an Image ID. `image` remains runtime placement only. Local `.hbr` submission
resolves exact handles first, then resolves external Image names to full
Repository Image IDs before sending the request. `image_publish` requires a
durable Automation; the snapshot Run endpoint accepts only command and Agent
Actions.

Changing `--image` keeps the inline Environment configuration's identity.
Renaming the Automation moves its generated inline configuration name
atomically while keeping that identity; a name collision rejects the rename.
Switching to a named Environment configuration or deleting the Automation
retires the inline configuration while keeping provenance for existing
Environments and queued snapshots; switching back creates a new inline
identity. `add` replaces a CLI-managed Automation by name under the same rules.
Inline configurations cannot be edited as named configurations or selected by
other Automations. Edit file-managed resources in `.hbr`.

Queued Runs keep their captured Image and Environment configuration. Existing
retained Environments keep their live filesystem when you change an Image.
Sharing a named Environment configuration or Image does not share a live
workspace.

## CLI

Create CLI-managed Automations, run CLI-managed or file-managed Automations, or
load a single `.hbr` Automation file for durable creation or approved snapshot
execution.

Create a CLI-managed command Automation:

```bash
hbr automations add test \
  --repo my-repo \
  --type command \
  --environment go-1.25 \
  -- go test ./...
```

Create a CLI-managed event-triggered Agent Automation:

```bash
hbr agents add coder \
  --repo my-repo \
  --backend codex \
  --prompt-file .hbr/agents/coder.md

hbr automations add post-agent \
  --repo my-repo \
  --type agent \
  --agent coder \
  --on post_assigned \
  --environment ubuntu-24.04 \
  --prompt-template-file .hbr/prompts/post-assigned.md
```

Create or update a durable CLI-managed Automation from `.hbr`:

```bash
hbr auto add post_agent --config .hbr/automations/post-agent.hbr
hbr auto add post_agent --config -
```

`hbr` selects the Automation block by declaration binding or `name`, validates
it with the same rules as `.hbr` apply, and saves it as a CLI-managed
Automation.

Inspect Automations:

```bash
hbr automations ls --repo my-repo
hbr automations show test --repo my-repo
```

Run manually:

```bash
hbr automations run test --repo my-repo --ref refs/heads/main
# Post context is optional for Event-scoped Agent work:
hbr auto run helper --repo my-repo --post first-task --ref refs/heads/main --follow
```

`--post` selects a readable Post in the same Repository for a durable Run and
supplies prompt and branch-workspace context. The Automation selects Actor Scope.
It cannot be combined with
`--config`.

Pass a question to a reusable Agent Automation after `--`:

```bash
hbr auto add ask_tug --agent tug --image base
hbr auto run ask_tug --follow -- "what is this repository about?"
hbr auto run ask_tug --post first-task --ref refs/heads/main --follow -- "summarize the open questions here"
```

An Agent Automation without an Automation prompt or template accepts runtime
input as its Event-specific instructions. Agent base instructions remain in place.
A configured template must explicitly reference runtime input; see
[manual prompt templates](prompt-templates.md#manual).
Fixed-purpose Automations reject unexpected input before recording the manual
Event or dispatching a Run. Command Automations do not accept runtime prompts.
Trailing words require `--`, and empty input is rejected. This input cannot be
combined with `--config`.

The manual Run API accepts an optional `prompt` string alongside `post` and
`ref`. Harbor stores it unchanged as `prompt` in the manual Event payload.
The same admission rules apply to API callers with `automation.execute`.
Runtime input supplies instructions, never additional permissions. Agent Grants,
the Repository grant and Automation Policies still bound the Run.

Run an exact snapshot of an approved Repository Automation:

```bash
hbr auto run --config check.hbr --execution-binding approved-check --repo my-repo --ref refs/heads/main
```

This requires both `automation.configure` and `automation.execute` and an exact
match to the selected approved Automation, including over the Operator socket.
See [Approved snapshot execution](automation-configuration.md#approved-snapshot-execution).

Remove a CLI-managed Automation:

```bash
hbr automations rm test --repo my-repo
```

## API

Repository Automation endpoints:

```text
POST /api/v1/repos/{repo}/automations
GET /api/v1/repos/{repo}/automations
GET /api/v1/repos/{repo}/automations/{automation}
DELETE /api/v1/repos/{repo}/automations/{automation}
POST /api/v1/repos/{repo}/automations/{automation}/runs
```

Resource URLs:

```text
/{repo}/automations
/{repo}/automations/{automation}
```

## Example record

```json
{
  "id": "12345678-aaaa-bbbb-cccc-123456789abc",
  "display_id": "automation-12345678",
  "name": "test-main",
  "repository": "my-repo",
  "enabled": true,
  "type": "command",
  "triggers": [
    {
      "event_type": "repo_push",
      "match": {
        "ref.name": { "equals": "refs/heads/main" }
      }
    }
  ],
  "workspace": {
    "source": "event.ref",
    "mode": "detached"
  },
  "action": {
    "environment": "go-1.25",
    "command": ["go", "test", "./..."],
    "timeout": "10m"
  },
  "created_at": "2026-06-04T19:00:00Z",
  "updated_at": "2026-06-04T19:00:00Z"
}
```

## Authenticated viewing

`automation.list` and `automation.read` are independent repository-wide
permissions. Neither implies the other, Run viewing, Configuration management,
or execution. Account Grants intersect the credential's saved token limits;
expiry, revocation, and current Grants are checked on every request and
response write. Administrator metadata provides no bypass.

`GET /<repository>/automations[.json]` requires `automation.list`. Collection
responses return summaries containing only `id`, `displayId`, `repositoryId`,
`repository`, `name`, `enabled`, `type`, `eventType`, `eventTypes`,
`managedBy`, `definitionRevision`, `createdAt`, and `updatedAt`. `type` is the
only Action field included. Unauthorized Repository collections fail without
disclosing contents.

`GET /<repository>/automations/<name-or-id>[.json]` requires `automation.read`.
Read-only detail responses add `configurationRedacted: true`, `ref`, `match`,
`includeSelfEvents`, `triggers`, `maxAttempts`, `scope`,
`deliveryMetadata`, `evaluation`, `schedule`, and optional `concurrency`.
Triggers include Event type, ref, match, and self-event selection. Delivery,
schedule, and evaluation include mode, Scope, delay, and key templates.
Concurrency includes `id`, `displayId`, `kind`, `name`, `limit`, and
`partitionKeyTemplate`. Authenticated HTML Automation detail pages omit related
Runs, which require separate Run read permissions.

Read-only viewing responses omit resolved Agents and Environment
configurations, commands, arguments, prompts and templates, environment
variables, Secret names and bindings, Backend or model overrides, and Image,
build, context, placement, and checkout settings. HTML views and
`hbr automations show` mark redacted configuration explicitly. Full
configuration details require both `automation.read` and `automations.manage`
on the Automation (within saved token limits). Viewing credentials cannot
create, update, delete, enable, disable, or run Automations.

Account and administration editors offer separate `automation-list` and
`automation-read` presets alongside their content-read permissions. Interactive
CLI credentials include both viewing permissions in their token limits; access
still requires current account Grants. Later Grants cannot widen a saved
token's limits; issue a replacement credential to expand them. Delegated
issuance also requires `authentication_access` and the issuer's grant limits to
allow the selected permissions. See
[Authentication and access](authentication.md#explicit-automation-viewing-access).

## Ordinary configuration

Durable add, update, and remove operations require `automation.configure`.
Harbor validates the final Action, Agent, and resolved Environment
configuration in the same Repository write transaction. Delivered Run inputs
require no Grant; subsequent Harbor operations require the selected Identity's
current Grants. Command creation selects the Repository unless `--run-as` or
`--no-run-as` changes it. Snapshot execution, including over the Operator
socket, requires `--execution-binding <name-or-id>`, both `automation.configure`
and `automation.execute`, and an exact match to the selected approved
Automation. See [Automations made by command](automation-configuration.md) for
supported references, Secret boundaries, and snapshot execution rules.

## Related

- [Runs](runs.md): Run state, logs, results, and Artifacts.
- [The `.hbr` language](hbr-blocks.md): `.hbr` syntax.
- [Conditions](conditions.md): Condition language for Trigger matching.
- [Prompt templates](prompt-templates.md): Agent prompt template fields.
- [Automations](../automations.md): concept guide.
