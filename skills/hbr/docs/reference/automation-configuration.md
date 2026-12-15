# Ordinary Automation configuration

This reference covers creating, updating, and removing Automations and named
concurrency rules by command or API, their permissions, and approved snapshot
execution.

Command and API configuration uses repository-wide `automation.configure` to
add, update, and remove Automations. Named concurrency rules use
`concurrency.read` to list or show rules and `concurrency.configure` to add,
update, or retire them. These permissions are independent of file-source
`automations.manage`, Automation viewing, and `automation.execute`. An account
with only `automation.configure` can save an Automation; starting a Run
separately requires `automation.execute`.

Default Repository roles grant `concurrency.read` to readers and both
configuration permissions to maintainers. An Operator can add supplemental
Policies and bounded Grants for selected Groups or Repositories after reviewing
all affected paths. Do not expand shared Policies or includes that could grant
access elsewhere. Live CLI sessions follow current account permissions. Saved
bounded tokens keep their recorded limits; explicit issuance capabilities are
`automation-configure`, `concurrency-read`, and `concurrency-configure`.

Command and Agent Automations can select Repository Images, Environment
configurations, and Agents. `hbr auto add --config` also submits a named
Environment configuration, which independently requires `environment.configure`;
reusable Agents and Images must already exist. Ordinary configuration rejects
host Secret bindings, Secret-bearing or managed Services, and Agents linked to
host Identities. It does not list, resolve, or manage host Secrets. Operators
retain ownership of Secret-bearing configuration; ordinary configuration cannot
edit a definition while keeping its Secret binding. Edit file-managed
Automations in their owning `.hbr` declaration. Built-in Actions use their own
management permissions.

Ordinary concurrency reads return capacity, identity, ownership class,
retirement state, and timestamps. They omit partition templates, source
declarations, and Automation binding IDs. Mutation responses also omit these
bindings.

## Run inputs and permissions

Harbor delivers the selected checkout and triggering Event to a Run without a
Grant. At Run start, Harbor reads current Post title, state, and Message text.
The input includes the triggering Message and earlier Messages, excluding
deleted Messages and later conversation. For an Event without a Message, its
recorded Event order bounds the conversation. Commands read this prepared input
through [`HBR_EVENT_PATH`](run-runtime.md#runtime-environment-variables).
Delivery grants the Run no permission to call Harbor.

Every subsequent Git, Post, or Harbor operation checks the Run's selected
Identity. A command created with `hbr auto add` acts as the Repository. Use
`--no-run-as` to run a command without permission to call Harbor. An Agent
Action acts as its Agent; a Grant names that Agent and a Policy. Every Secret
requires `secret.use`; Harbor refuses a Run that lacks it.

```sh
hbr auto add check --repo demo --image go -- go test ./...
hbr auto add sandbox --repo demo --image go --no-run-as -- go test ./...
```

Selecting the Repository or an Agent requires `identity.act` on that Identity.
Use `--run-as caller` for manual work under your own current Repository
permissions, with `--confirm-caller` in noninteractive scripts. See
[Automation identity](automations.md#identity) for confirmation and permission
checks.

Creating an Automation records its accepted Agent, Environment configuration,
and Image selection. If another credential edits a shared dependency, update the
Automation to accept those dependencies (for example, `hbr auto update check --enable`).
Queued Runs and retries keep their recorded snapshots.

Deleting an Automation retires its execution Identity, including for retries.
Recreating the same name creates a new resource; retained Runs keep their
recorded Identity.

### Infrastructure prerequisites

Provision these once for the installation or Repository before setting up
Automations:

- A Docker runtime reachable by the server, with Images it can pull or use
  locally.
- An enrolled maintainer account with repository-scoped configuration,
  execution, Image, and Agent control permissions. Run visibility and log
  following use separate read permissions.
- A Repository grant permitting the operations the selected Identity needs.
- For Agent work, the Agent's Backend signed in on the server host: Codex with
  `hbr codex login` or Claude Code with `hbr claude login`. Provider credentials
  are installation infrastructure, not host Secret bindings supplied by a
  maintainer.

See [Automations](../automations.md#first-command-automation) for a quick
walkthrough. Manual Agent execution uses
`hbr auto run helper --post <post> --ref main --follow`. The Post must belong to
the Repository and pass `post.read`; its metadata supplies workspace context.
Omit `--post` for command work. Assignment-triggered Agent work gets workspace
context from its Event.

## Approved snapshot execution

Submit an exact snapshot of an approved Automation with:

```sh
hbr auto run --config check.hbr --execution-binding approved-check \
  --repo demo --ref refs/heads/main
```

The optional positional argument selects a declaration in the submitted
Configuration. `--execution-binding` selects an existing Automation by name or
ID in the target Repository. `POST /{repo}/automations/runs` carries
`executionBinding` alongside `automation`, `ref`, `configSource`, `concurrency`,
and `concurrencyPartition`.

Both `automation.configure` and `automation.execute` must pass current
permissions and saved token limits. The selected Automation must already exist.
Submitted Configuration cannot install Grants or execution Identities.

The Automation name, enabled state, Trigger, Action, attempts, Scope, schedule,
Agent, and Environment configuration must match the selected Automation exactly
after Repository reference resolution. The CLI resolves Environment Image names
to Repository Image IDs. Only command and Agent Actions are eligible, and
execution requires a valid Actor Scope. This snapshot interface has no Post
Actor selection; use a durable Automation with `--post` for manual Agent work.
Inline concurrency must match the approved rule; named concurrency applies only
to durable Runs. Harbor rejects host Secrets, Secret-bearing or managed
Services, and host-linked Agent Identities. Missing, foreign, and mismatched
definitions return a generic denial without revealing the approved
configuration.

The Run records the selected Automation ID and frozen Automation, Agent,
Environment configuration, Image, and concurrency settings. It keeps its
selected Actor, and subsequent operations check current Grants. No durable
Automation is created or updated. Every caller, including the Operator, must
select the approved binding.
