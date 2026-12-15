# Prompt template reference

This reference defines prompt template syntax, rendering behavior, and
available fields for Agent Automations. See [Agents](../agents.md) for the
workflow guide.

Save this Configuration as `.hbr/agents.hbr` and the template below as
`.hbr/prompts/post-assigned.md`. Run `hbr config check .hbr` before committing.
The `profile` block selects `hbr-blocks/v2`; keep only one `profile`
declaration across `.hbr/`.

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image work_image { source = "ubuntu:24.04" }
  environment work { image = work_image }
  agent coder {
    backend = codex
    prompt = "Inspect the assigned Post and report evidence."
  }
  automation post_agent {
    trigger on post_assigned {
      assignee.identity == automation.agent.identity
    }
    action = agent_run {
      agent           = coder
      environment     = work
      prompt          = "Work on the assigned Post."
      prompt_template = file("./prompts/post-assigned.md")
    }
  }
}
```

```gotemplate
{{ .Prompt }}
{{ with .Post }}Post: {{ .ShortID }} — {{ .Title }}{{ end }}
Event: {{ .Event.Type }}
```

The Agent supplies reusable base instructions. The Automation supplies
Event-specific instructions through its prompt and template. Both Codex and
Claude use this template contract; see [Backends](agents.md#backends).
Selecting an Agent also selects its Identity. Templates grant no permissions;
see [Automation identity](automations.md#identity).

For file-managed Automations, Harbor reads the template from the applied
Configuration revision and stores the rendered prompt with each Run. For
command-managed Automations, Harbor stores the template text at creation or
update. `--prompt-template-file` reads a local file at that time; later edits
to that file do not alter the Automation or a Run's pinned input.

## Language

Templates use Go's `text/template` syntax:

```gotemplate
{{ .Prompt }}
{{ .Post.Title }}
{{ .Event.Type }}
{{ range .Post.Messages }}{{ .Author.DisplayName }}: {{ .Body }}{{ end }}
```

Rendering uses strict missing-key behavior. If a template references a missing
map key, unknown field, or unavailable object, the Run fails before the Agent
starts. Guard optional objects with `if` or `with`:

```gotemplate
{{ if .Post }}
Assigned post: {{ .Post.ID }}
{{ end }}
```

The rendered output is the Event-specific prompt sent to the Agent for that
Run. When you supply both `prompt` and `prompt_template` in `.hbr` (or both
`--prompt` and `--prompt-template-file` on the CLI), the Automation prompt is
available as `.Prompt`; Harbor does not prepend it automatically.

Each Agent Automation Run stores its rendered prompt as an input Artifact named
`prompt.md`. Inspect it with:

```bash
hbr runs artifact get run-d9e433ed prompt.md
```

## Common parameters

These parameters are available in every Agent Automation template render:

- `.Prompt`: Automation prompt text from `.hbr` `prompt`, `--prompt`, or
  `--prompt-file`.
- `.Repository.StorageID`: Repository storage ID.
- `.Repository.Ref`: Event or request ref for this Run, when known.
- `.Repository.Commit`: commit checked out in the Run workspace.
- `.Run.ID`: Run ID.
- `.Run.Type`: Run type.
- `.Automation.ID`: Automation ID.
- `.Automation.Name`: Automation name.
- `.Automation.EventType`: Event type the Automation subscribes to.
- `.Automation.Ref`: configured Automation workspace ref, when present.
- `.Automation.Type`: Automation type, such as `agent`.
- `.Automation.Environment`: runtime Environment configuration name.
- `.Automation.AgentBackend`: Agent Backend, such as `codex`.
- `.Automation.AgentModel`: model override, when configured.
- `.Event.ID`: Repository Event ID.
- `.Event.Type`: Repository Event type.
- `.Event.Ref`: Event or request ref, when known.
- `.Event.Commit`: Event commit, when known.
- `.Event.Payload`: Event-specific payload map.
- `.Event.Prompt`: runtime prompt input for a manual Event, or an empty string.
- `.Workspace.Path`: concrete checkout directory, including its retained path
  on reuse.
- `.Workspace.Mode`: `detached` or `branch`, when known.
- `.Workspace.Source`: source used to select the checkout commit, when known.
- `.Workspace.Ref`: full branch ref for branch workspaces.
- `.Runtime.CommentCommand`: command an Agent can run for progress comments.
- `.Runtime.ResultBehavior`: short note on whether Harbor posts the final Run
  result automatically or keeps it on the Run.
- `.Runtime.PostID`: target Post ID, for Post-related Events.
- `.Post.ShortID`: typed Post display ID, such as `post-d9e433ed`, for
  Post-related Events.
- `.Message`: triggering Message details, for Post Message Events.

## `manual`

Start a manual Automation Run with:

```bash
hbr automations run <automation> --repo hbr --ref refs/heads/main
```

Typical parameters:

- `.Event.Type`: `manual`.
- `.Event.Ref`: requested ref, if supplied.
- `.Event.Commit`: resolved Event commit, when known.
- `.Event.Payload.automationId`: Automation ID for the manual Run.
- `.Event.Prompt`: optional runtime prompt input, also available as `.Event.Payload.prompt`.
- `.Post`: selected Post when the caller supplies `--post`; otherwise not set.

To accept runtime input in a configured template, reference `.Event.Prompt` or
`.Event.Payload.prompt`. For example, save this as `ask-post.tmpl`:

```gotemplate
{{ .Prompt }}
{{ with .Post }}Post: {{ .Title }} ({{ .ShortID }}){{ end }}
Question: {{ .Event.Prompt }}
```

```bash
hbr auto add ask_post --agent tug --image base --prompt "Answer using the Post context." --prompt-template-file ask-post.tmpl
hbr auto run ask_post --post first-task --follow -- "summarize the open questions here"
```

Admission checks parsed template expressions, including conditional branches,
variables, `with`, called templates and literal-key `index` access, such as
`{{ index .Event.Payload "prompt" }}`. Comments, string literals, unused template
definitions and aggregate Event or payload references do not opt in.
Computed keys cannot establish opt-in; reference the runtime field explicitly.
A template controls where runtime input appears; Harbor does not append it.
When runtime input is absent, `.Event.Prompt` is empty. Use `index` to read the
optional payload key safely.

## `repo_push`

Push Events record a Git ref update.

Typical parameters:

- `.Event.Type`: `repo_push`.
- `.Event.Ref`: pushed ref.
- `.Event.Commit`: pushed commit.
- `.Event.Payload`: push Event details.
- `.Post`: not set.

Example template:

```gotemplate
Review the pushed ref {{ .Event.Ref }} at {{ .Event.Commit }}.
Summarize anything that needs human attention.
```

## `post_assigned`

Create a Post Assignment Event with:

```bash
hbr posts assign --repo hbr <post> --to coder
```

Typical parameters:

- `.Event.Type`: `post_assigned`.
- `.Event.Payload.actor`: Actor that assigned the Post, when known.
- `.Event.Payload.post`: assigned Post object.
- `.Event.Payload.assignee`: assigned Actor object.
- `.Runtime.PostID`: assigned Post full ID.
- `.Post`: assigned Post details.

`.Post` contains:

- `.Post.ID`
- `.Post.Slug`
- `.Post.Type`
- `.Post.Title`
- `.Post.Status`
- `.Post.Tags`
- `.Post.Author`
- `.Post.Messages`
- `.Post.Anchors`

Each Message in `.Post.Messages` contains:

- `.ID`
- `.Body`
- `.Format`
- `.CreatedAt`
- `.Author`

Each Anchor in `.Post.Anchors` contains:

- `.ID`
- `.Ref`
- `.Object`
- `.Commit`
- `.Path`
- `.Artifact`
- `.StartLine`
- `.EndLine`

Example template:

```gotemplate
{{ .Prompt }}

You were assigned this hbr post:

Post: {{ .Post.ID }}
Kind: {{ .Post.Type }}
Title: {{ .Post.Title }}
Tags: {{ range .Post.Tags }}{{ . }} {{ end }}

Use `{{ .Runtime.CommentCommand }}` for progress updates.
{{ .Runtime.ResultBehavior }}

Messages:
{{ range .Post.Messages }}
---
{{ .Author.DisplayName }} at {{ .CreatedAt }}
{{ .Body }}
{{ end }}

Anchors:
{{ range .Post.Anchors }}
- ref={{ .Ref }} commit={{ .Commit }} path={{ .Path }} artifact={{ .Artifact }} lines={{ .StartLine }}-{{ .EndLine }}
{{ end }}
```

The runner creates the workspace described in [Automations](../automations.md).
Post Anchors pass branch, commit, file, line, or Artifact context into the
prompt for the Agent to inspect.

## `post_message_*`, `post_reference_*`, and `post_actor_mentioned`

Harbor emits Post Message, reference, and Mention Events when conversation on a
Post changes.

Event types:

- `post_message_created`
- `post_message_edited`
- `post_reference_added`
- `post_reference_removed`
- `post_actor_mentioned`

Typical parameters:

- `.Event.Type`: one of the Post Message, reference, or Mention Event types.
- `.Event.Payload.actor`: Actor that caused the Event.
- `.Event.Payload.post`: Post object.
- `.Event.Payload.message`: Message object, including its original `author`.
- `.Event.Payload.references`: parsed Message references, when available.
- `.Event.Payload.reference`: resolved reference added or removed, for
  `post_reference_added` and `post_reference_removed`.
- `.Event.Payload.mentionedActor`: newly mentioned Actor, for
  `post_actor_mentioned`.
- `.Event.Payload.references`: every matching occurrence for the mentioned
  Actor on `post_actor_mentioned`.
- `.Runtime.PostID`: target Post full ID.
- `.Post`: Post details.
- `.Message`: triggering Message details.

Canonical payload shape:

```json
{
  "actor": {
    "id": "actor-id",
    "handle": "admin",
    "kind": "human",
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
      "kind": "human",
      "displayName": "Alice"
    }
  },
  "references": []
}
```

`.Message` contains:

- `.Message.ID`
- `.Message.Body`
- `.Message.Format`
- `.Message.CreatedAt`
- `.Message.Author`

Message references live in `.Event.Payload`, not on `.Message.References`. Raw
payload keys keep their JSON spelling, such as `rawText` and `targetId`. Use
`index` to guard optional map keys under strict missing-key behavior.
`.Message.Author` and `.Post.Author` expose `ID`, `Type`, `Handle`,
`DisplayName`, `ActorRef`, and `Mention`.

Example template:

```gotemplate
{{ .Prompt }}

A post message changed.

Event: {{ .Event.Type }}
Post: {{ .Post.ID }}
Title: {{ .Post.Title }}
Message: {{ .Message.ID }}
Author: {{ .Message.Author.DisplayName }} ({{ .Message.Author.Mention }})

Message body:
{{ .Message.Body }}

References:
{{ range (index .Event.Payload "references") }}
- {{ .kind }} {{ .rawText }} status={{ .status }} target={{ index . "targetId" }}
{{ end }}

Use `{{ .Runtime.CommentCommand }}` if you need to reply to the post.
{{ .Runtime.ResultBehavior }}
```

Post Message Automations follow the Trigger's self-event rule. By default, an
Automation ignores Actor-attributed Events caused by its own Runs. Other
Automations can still match those Events, even when they use the same Agent.

## `run_lifecycle`

Harbor emits `run_lifecycle` Events as Runs transition through execution.

Typical parameters:

- `.Event.Type`: `run_lifecycle`.
- `.Event.Payload.run`: compact Run snapshot.
- `.Event.Payload.automation`: associated Automation, when known.
- `.Post`: not set.

Run payloads carry Run identity, status, previous status, retry linkage, typed
reason, attempts, Trigger context, checkout commit, workspace ref, and result
fields when present. Use these Events to react to failed Runs or run follow-up
analysis after a Run succeeds.

## `config_*`

Harbor emits Configuration Events when it applies `.hbr` files.

Event types:

- `config_applied`
- `config_apply_failed`

Typical parameters:

- `.Event.Type`: one of the Configuration Event types.
- `.Event.Payload.config`: apply state, including source commit, config tree,
  profile version, status, and apply time.
- `.Event.Payload.diagnostics`: failure diagnostics for `config_apply_failed`.
- `.Post`: not set.

## Definition events

Harbor emits definition Events when repository-local Automations, Agents, or
Environment configurations are created, updated, or deleted.

Event types:

- `automation_created`, `automation_updated`, `automation_deleted`
- `agent_created`, `agent_updated`, `agent_deleted`
- `environment_created`, `environment_updated`, `environment_deleted`

Typical parameters:

- `.Event.Payload.automation`: Automation snapshot for Automation Events.
- `.Event.Payload.agent`: Agent snapshot for Agent Events.
- `.Event.Payload.environment`: Environment configuration snapshot for
  Environment configuration Events.
- `.Post`: not set.

These payloads are compact snapshots suited for matching and prompts. They omit
large prompt bodies, logs, and runtime output.

## `environment_instance_*`

Harbor emits Environment lifecycle Events as manual or Automation Environments
are created, started, stopped, and deleted.

Event types:

- `environment_instance_created`
- `environment_instance_started`
- `environment_instance_stopped`
- `environment_instance_deleted`

Typical parameters:

- `.Event.Type`: one of the Environment lifecycle Event types.
- `.Event.Payload.environmentInstance`: compact Environment snapshot.
- `.Event.Payload.environment`: associated Environment configuration summary.
- `.Post`: not set.

Environment snapshots include identity, status, workspace ref, container
identity, runtime backend, Scope, Actor, creation provenance, instance key, and
timestamps. Use these Events for Automations that react to Environment
availability or cleanup.

`{{ .Workspace.Path }}` is the concrete checkout directory inside the current
Environment, including its retained path on reuse. The Image's checkout
template is separate from this resolved path.

Directed delivery keeps `.Event.Payload.post` as the source Post while `.Post`
is the destination conversation. Harbor appends the canonical introducing
source Message (including its author and qualified address) even when that
Message lives outside the destination conversation. Transient matching fields
`recipientPost.*` and `ownMention` are not persisted in `.Event.Payload`; see
[Mentions and delivery to an Actor](post-actor-delivery.md#matching-destination-context).
