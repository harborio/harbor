# Run reference

A Run is one execution of an Automation. It records the durable operational
history, logs, results, and Artifacts for Harbor work. See
[Automations](../automations.md) for the concept guide and
[Concurrency rules](concurrency-rules.md) for admission limits and diagnostics.

## Identity

Runs are immutable execution records.

Fields:

- `id`: stable UUID-backed identifier.
- `display_id`: typed short ID, such as `run-d9e433ed`.
- `automation_id`: Automation that created the Run, when applicable.
- `automation_name`: Automation name when the Run was created.
- `repository`: Repository name or storage identity.
- `type`: Run type.
- `status`: current lifecycle status.
- `retry_of_run_id`: source Run ID when this Run was created as a retry.
- `reason_code`: compact machine-readable terminal reason, when present.
- `reason_message`: human-readable terminal reason, when present.
- `last_error`: diagnostic error text retained for compatibility. Do not derive
  Run semantics from this field.
- `created_at`: creation timestamp, including pre-queue scheduled time.
- `started_at`: timestamp when claimed by a runner.
- `finished_at`: completion timestamp.
- `updated_at`: last state transition timestamp.

When a matching `repo_push` Automation has a missing execution binding, missing
Environment configuration or Agent, or changed dependencies, Harbor records a
terminal `failed` Run of type `automation.dispatch_blocked` with reason code
`dispatch_blocked`. Its `reason_message` describes the failure and repair. This
record has no execution Actor and never enters the worker queue. Inspect it
with `hbr runs show <run-id>` or the web UI, fix the Automation, and start a
new manual Run; retrying a `dispatch_blocked` Run is unsupported. Replaying the
same Event and Automation revision preserves the original Run. Transient
permission, storage, or queue errors keep the push Event pending for
reconciliation instead of recording a terminal configuration failure.

Run IDs are the primary handles for logs, Artifacts, retry, and cancellation.

## Permissions

Grants can scope `run.read`, `run.logs`, `run.retry`, and `run.cancel` to one
Run. For example, request permission to read one Run in `product`:

```sh
hbr grants request inspect-run --operation run.read --target-repo product \
  --object run-d9e433ed --reason "Inspect this Run's failure"
```

Harbor resolves typed IDs and unique short IDs to the full Run ID. The Grant
permits only that Run; a retry creates a separate Run with a new ID. Listing
Runs requires repository-wide `run.list`. Reading logs requires `run.logs`.
Retrying or canceling a Run also requires `run.read` on that Run. Reading
Artifacts requires `artifact.read`. Current permissions, saved token limits,
and runtime execution limits still apply.

## Types

Run type identifies the kind of work executed:

- `command`: command Automation Run.
- `agent`: Agent Automation Run.
- `dispatch`: failed Automation preparation (`automation.dispatch_blocked`).
- `push-sync`: built-in push Sync Run.
- `mirror-refresh`: built-in Mirror refresh Run.

## Status

Run statuses:

- `scheduled`: fixed collection deadline has not arrived.
- `scheduling`: deadline arrived and Harbor is reconciling every Repository
  Event through the close cutoff.
- `awaiting_approval`: held until an authorized Actor approves execution.
- `superseded`: replaced by a newer held Run for the same Automation and Scope.
- `queued`: waiting for a runner.
- `running`: claimed and executing.
- `succeeded`: completed successfully.
- `failed`: concrete execution or dispatch-preparation failure.
- `canceled`: stopped by a cancellation request.
- `interrupted`: stopped before completion by runner or host lifecycle.
- `dead`: outcome cannot be classified or trusted.

Lifecycle progression:

```text
scheduled -> scheduling -> queued -> running -> terminal
     |            |
     +------------+-----> canceled
```

An `every` scheduled Run finalizes its Trigger context at creation. A `latest`
Run leaves Trigger context and Action input unset until it reaches `queued`;
its schedule candidate is diagnostic only. Run detail exposes the schedule
mode, first Event time, fixed deadline, rendered key, candidate Event, distinct
Event count, and ordered Event IDs.

Deadline closure records the highest durable Repository Event order and waits
until all Events through that cutoff finish Automation dispatch before queueing
a `latest` Run. Startup and periodic repair resume dispatch and finalization
idempotently.

## Attempts

Each Run is one execution record. Retrying a Run creates a new queued Run
instead of returning the terminal source Run to `queued`.

Fields:

- `attempts`: attempt ordinal.
- `max_attempts`: retry policy value captured from the Automation.
- `retry_of_run_id`: source Run ID when created as a retry.
- `reason_code`: machine-readable terminal category.
- `reason_message`: human-readable terminal detail.

Retries preserve the original Trigger context.

`scheduled` and `scheduling` Runs are nonterminal and cannot be retried. A
canceled pre-queue `every` Run is retryable because its provenance was
finalized at creation. A canceled pre-queue `latest` Run is not retryable
because its execution provenance was not finalized. Accepted retries queue
immediately without re-entering the Automation schedule.

## Queue concurrency

The host Run queue attaches zero or more typed, counted constraints to each
queued Run. Each constraint has a type, an opaque identity key, and a positive
capacity. A Run starts only when every required constraint has capacity; claim
records all holders atomically or none. Capacity `1` serializes matching Runs;
higher capacities admit that many concurrent holders.

`hbr serve --run-concurrency <n>` caps total active Runs on the server. The
default is `1`. Claiming records this server-wide cap alongside the Run's other
constraints.

Completion, failure, cancellation, and interruption release holders; startup
recovery releases holders for interrupted Runs. Blocking diagnostics expose
constraint type and occupancy, never the opaque identity key. Harbor adds
capacity-one constraints for work that cannot overlap: persistent Environments,
persistent Agent threads, Sync and Mirror Runs, Image builds, and image
publications.

Persistent Environment Runs share a repository-scoped constraint key built from
the Environment configuration ID and rendered environment key:

```text
repo:<storage_id>:environment:<environment_id>:<environment_key>
```

This serializes Runs that reuse the same Environment so workspace and home
directory writes do not overlap.

Persistent Agent thread Runs share a repository-scoped digest of Repository,
Agent (or inline Action slot), typed Scope, conversation configuration, and
generation:

```text
scoped:v1:<sha256>
```

Different persistent conversations run independently while two Runs never share
the same provider thread concurrently.

## Agent usage analytics

Runs of Agent Automations may include a `usage` object. `usage.totals` holds
the Run-wide aggregate and `usage.attempts` records each attempt separately.
Token, compaction, and model fields are optional telemetry and may be absent
when not reported.

Effective model telemetry comes from the provider rather than the Automation's
requested model:

- `model`: most-used effective model.
- `models`: full breakdown as `{model, calls}` entries.
- `modelCalls`: count of unique upstream provider responses.

Harbor counts one call per unique provider response ID; incremental token
updates do not add calls. Counts apply to the Run's root thread and turn;
nested thread Events do not affect the breakdown. Input tokens include cached
tokens on both Backends. `models` is ordered by call count descending, then
model name ascending; `model` picks the first entry. Responses without a
reported model still increment `modelCalls` without adding a named entry.

## Trigger context

Trigger context records why the Run exists.

Fields:

- `event_id`: source Event ID.
- `event_type`: source Event type.
- `event_ref`: Event Git ref, when present.
- `event_commit`: commit captured from the Event, when known.
- `requested_ref`: ref supplied for a manual Run.
- `actor`: User, Agent, or system Actor that caused the Run.
- `payload`: Event-specific structured payload.
- `post_id`: target Post for Post-related Events, when known.
- `message_id`: triggering Message for Post Message Events, when known.

Runs use immutable commit context whenever available. For example, a
push-triggered Run checks out the pushed commit rather than whatever the branch
points to when a runner starts.

## Workspace

Workspace fields describe the Repository state prepared for the Run.

Fields:

- `workspace_source`: source used to select the checkout commit.
- `checkout_commit`: commit checked out in the workspace.
- `workspace_ref`: initially selected branch ref, when present.
- `repository_remote`: runtime remote URL visible inside the workspace.

Detached workspaces start at a fixed commit. Branch workspaces start on
`workspace_ref`. Effective permissions govern allowed Git write refs.

Runs execute in an Environment's workspace and home directory. Ephemeral Runs
create an Environment that Harbor deletes after persisting results and
Artifacts. Persistent Runs reuse an existing Environment and follow its
lifecycle. Store durable output in Run logs, Artifacts, Repository refs, or
persistent Environment storage.

## Runtime

Runtime fields describe where and how the Run executes.

Fields:

- `environment`: runtime Environment configuration name.
- `runner`: runner or worker identity.
- `timeout`: maximum duration.
- `started_by`: runner identity that claimed the Run.
- `runtime_socket`: internal runtime socket path, when exposed.

Command and Agent Automation Runs execute in managed Environments. Built-in
Runs use a narrower runtime suited to the operation.

## Logs

Logs are chronological execution evidence.

Log fields:

- `run_id`: Run ID.
- `timestamp`: log timestamp.
- `stream`: stream name (`stdout`, `stderr`, `system`, or `agent`).
- `message`: log text.

`hbr runs logs <run>` prints recent persisted logs. Add `--follow` to stream
entries until the Run reaches its terminal output boundary. Command output is
recorded in bounded batches while running; Agent output is recorded as response
deltas arrive.

## Results

A result is the primary outcome Harbor displays directly.

Fields:

- `summary`: short human-readable result.
- `status`: optional result-specific status.
- `artifact_id`: primary Artifact ID, when the full result is stored as an
  Artifact.
- `metadata`: structured producer-specific metadata.

If the Agent has not set a result, Harbor summarizes its final reply in the Run
result. With `artifact.write`, Harbor also saves the full reply as `result.md`
and links that Artifact to the result. A silent turn adds no result.

## Artifacts

Artifacts are persisted output files attached to a Run.

Artifact fields:

- `id`: Artifact identifier.
- `name`: human-facing Artifact name.
- `kind`: `input`, `output`, or producer-specific kind.
- `content_type`: detected or declared content type.
- `size`: byte size.
- `created_at`: creation timestamp.
- `primary`: whether this Artifact is the main result Artifact.

Common examples:

- `prompt.md`: rendered Agent prompt input.
- `result.md`: Agent result output.
- `dist/app.tar.gz`: build output.

## CLI

List and inspect Runs:

```bash
hbr runs ls
hbr runs ls --repo my-repo --status failed --type automation.run --limit 25
hbr runs ls --all-repositories --json
hbr runs show run-d9e433ed
hbr runs logs run-d9e433ed
hbr runs logs run-d9e433ed --follow
```

`hbr runs ls` defaults to the current checkout's Repository on the signed-in
Harbor server. Pass `--repo` (or `--repository`) to select one explicitly, or
`--all-repositories` to query across the server. `--status`, `--automation`,
`--type`, and `--ref` compose; `--limit` and `--offset` paginate results.
`--json` returns `{"runs":[...]}` with complete Run records.

Retry and cancel:

```bash
hbr runs retry run-d9e433ed
hbr runs cancel run-d9e433ed
```

Inspect Artifacts:

```bash
hbr runs artifact ls run-d9e433ed
hbr runs artifact get run-d9e433ed result.md
```

## API

Run collection:

```text
GET /api/v1/runs?repository={repo}&status={status}&automation={automation}&type={type}&ref={ref}&limit={limit}&offset={offset}
GET /api/v1/runs/{run}
POST /api/v1/runs/{run}/retry
POST /api/v1/runs/{run}/cancel
GET /api/v1/runs/{run}/logs
GET /api/v1/runs/{run}/logs/follow
GET /api/v1/runs/{run}/artifacts
GET /api/v1/runs/{run}/artifacts/{artifact}
```

`GET /api/v1/runs/{run}/logs` returns recent log entries. Use `after=<log-id>`
and `limit=<n>` (1 to 1000) to page forward from a known entry.

`GET /api/v1/runs/{run}/logs/follow` streams newline-delimited JSON containing
`status` events (Run responses) and `log` events (log entries). Successful
streams end with a `done` event once replay reaches the sealed output boundary
and the Run is terminal.

Followers replay persisted log entries by cursor and receive updates as new
logs, status transitions, and cancellations commit. Run responses expose
`output.state` (`pending`, `complete`, `incomplete`, or `legacy`) and
`output.lastLogId`. Output completion is distinct from terminal status: a
canceled Run can become terminal while output still drains. Harbor records
`complete` with the final `lastLogId` cursor only after log producers flush
without write errors; subsequent log appends are rejected.

Browser and API followers drain through the sealed `lastLogId` cursor before
finishing, including after reconnect with `after`. `incomplete` indicates a
producer or output write error, a restart before sealing, or an undrained
cancellation or monitor shutdown. For `incomplete` output, followers replay all
saved entries, then the browser flags incomplete output, the API emits an
`error` event, and `hbr` returns an error. `hbr` also returns an error on an
unexpected EOF before `done`.

Runs recorded without an output completion boundary report `legacy`. For those
Runs, followers close after terminal status replay without guaranteeing full
output completeness.

Repository-scoped Run URLs:

```text
/{repo}/runs/{run}
/{repo}/runs/{run}/logs
/{repo}/runs/{run}/logs.stream
/{repo}/runs/{run}/artifacts/{artifact}
```

## Example record

```json
{
  "id": "d9e433ed-aaaa-bbbb-cccc-123456789abc",
  "display_id": "run-d9e433ed",
  "automation_id": "12345678-aaaa-bbbb-cccc-123456789abc",
  "automation_name": "test-main",
  "repository": "my-repo",
  "type": "command",
  "status": "succeeded",
  "retry_of_run_id": "",
  "reason_code": "",
  "reason_message": "",
  "event_type": "repo_push",
  "event_ref": "refs/heads/main",
  "event_commit": "18f4c2...",
  "checkout_commit": "18f4c2...",
  "environment": "go-1.25",
  "attempts": 1,
  "max_attempts": 1,
  "result": {
    "summary": "Tests passed"
  },
  "created_at": "2026-06-04T19:00:00Z",
  "started_at": "2026-06-04T19:00:01Z",
  "finished_at": "2026-06-04T19:00:42Z"
}
```

## Wait for completion

`hbr runs watch <run> --timeout 10m` waits for a Run to reach a terminal
status, including an already-finished Run. Select the Repository with `--repo`
or from the current checkout. The default timeout is `5m`; durations must be
greater than zero and at most `24h`, covering both connection and wait time.

The command prints `run-<id> <status>`. With `--json`, it prints one JSON
object with `id`, `status`, and `terminal`. Exit status is `0` for `succeeded`
and `1` for `failed`, `dead`, `canceled`, `interrupted`, `superseded`, timeout,
access error, or transport error. Watch observes only the named Run; a retry
creates a separate Run. A timeout does not cancel the Run. On network error,
rerun `hbr runs watch` to check current status.

Watching requires `run.read` for that Run. Inside an Environment, watching also
requires frozen repository-read permission and is limited to the current
Repository. Listing, logs, Artifacts, and Run control each require their own
permission; watching grants none of them. The server checks permissions when
subscribing, while waiting, and before returning the status response.

## Related

- [Automations](automations.md): Automation configuration.
- [Prompt templates](prompt-templates.md): Agent prompt Artifacts.
- [Run runtime](run-runtime.md): runtime contract.
