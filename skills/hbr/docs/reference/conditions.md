# Conditions reference

Conditions express Event matching for Automation Triggers in `.hbr`
Configuration. This reference defines the condition language: subject types,
predicates, named Conditions, operators, static checking, and compilation to
runtime match policies.

See [Automations](automations.md) for Trigger fields and
[The `.hbr` language](hbr-blocks.md) for general `.hbr` syntax.

Harbor rejects an unknown Event path and lists the known full paths for that
Event type. For example, a `repo_push` Trigger uses `ref.name`, not
`event.ref`.

## Model

A **Condition** is a typed predicate: an assertion about a subject of a
declared type. A group of Conditions that must all hold is itself a Condition.
A Condition takes one of three forms:

- A **predicate**: `assignee.identity == automation.agent.identity`.
- A **reference** to a named Condition: `assigned_to_my_agent`.
- A **named Condition**: a `condition <name> on <type> { ... }` block grouping
  other Conditions.

A Trigger declares its subject type with `on` and matches when an Event of that
type satisfies all of its Conditions:

```hbr
trigger on post_assigned {
  assignee.identity == automation.agent.identity
}
```

The boolean structure is fixed:

- Conditions inside one Trigger or named Condition combine with AND.
- Multiple `trigger {}` blocks on one Automation combine with OR. An Automation
  runs at most once per Event, even when several Triggers match.
- `in` provides OR over values at the leaf; `on a, b` provides OR over Event
  types at the header.
- `!=`, `not in`, `not contains`, and `absent` provide negation at the leaf.

There are no boolean operators, nesting, or precedence rules. Any boolean
combination of predicates can be written in this disjunctive normal form.

## Subject types

`on <type>` declares the subject of a Trigger or named Condition. The subject
type determines which field paths are valid in the body, checked at the
definition site.

For Triggers, subject types are Event types. The same underscore Event name is
used in `.hbr` files, API payloads, Event records, and CLI output.

`event` is the base type carrying the fields every Event has (the Event
`actor`). Any Trigger can reference a Condition declared `on event`.

A comma-separated list declares a union:

```hbr
condition message_from_user on post_message_created, post_message_edited {
  actor.kind == "user"
}
```

Harbor checks a union body against the schema intersection: a path is valid
only if every listed type carries it with a compatible shape.

Manual Runs are explicit requests, not Event subscriptions. An Automation with
no `trigger` blocks runs only on demand, and any enabled Automation can be run
manually regardless of its Triggers. Harbor records manual requests as durable
`manual` Repository Events so manual Runs share the same Event context and
inspection surface.

## Predicates

A predicate has a payload path, an operator, and (for most operators) a value:

```text
predicate = path operator [value]
```

Operators:

| Operator       | Meaning                                                |
| -------------- | ------------------------------------------------------ |
| `==`           | field exists and equals the value                      |
| `!=`           | field exists and does not equal the value              |
| `in`           | field exists and equals one of the listed values       |
| `not in`       | field exists and equals none of the listed values      |
| `starts_with`  | string field exists and begins with the string value    |
| `contains`     | array field exists and contains a matching element     |
| `not contains` | array field exists and contains no matching element    |
| `exists`       | field is present                                       |
| `absent`       | field is not present                                   |

`exists` and `absent` take no value:

```hbr
post.assignee exists
post.slug absent
```

`in` and `not in` take a list:

```hbr
actor.kind in ["user", "integration"]
```

`contains` and `not contains` take a scalar or a map literal. A map literal
matches an array element when every listed key matches; the element may have
additional fields:

```hbr
references contains {
  kind     = "actor"
  targetId = automation.agent.actor_id
}
```

Inside a map literal, `=` binds literal data keys rather than statements.
Predicate operators never appear inside literals.

### Absent fields fail closed

Every predicate except `absent` requires the field to exist. In particular,
`!=` and `not in` never match an Event missing that field. Match a missing
field only with explicit `absent`.

### Paths

Paths name subject fields with dot notation, matching payload spelling
verbatim:

```hbr
assignee.identity == automation.agent.identity
ref.name == "refs/heads/main"
message.author.kind == "user"
```

Harbor validates paths against the declared subject type where the body is
written. Write predicates with dotted paths rather than nested blocks.

### Values

A predicate value is a literal (string, number, bool, list, or map) or a
**selector**. Selectors are bare dotted identifiers resolved from the
evaluation context, from a closed set:

- `automation.id`
- `automation.name`
- `automation.agent.id`
- `automation.agent.identity`
- `automation.agent.actor_id`

`automation.agent.identity` compares the full qualified Identity;
`automation.agent.actor_id` compares only the Repository Actor ID.

Harbor rejects unknown selectors at check time. Strings are always quoted
literals and selectors are never quoted. For example,
`run.type == "automation.run"` compares the Run type against a string literal.

Selectors refer to the evaluation context, not the Event subject.

## Named conditions

Declare a reusable Condition inside `repo {}` with
`condition <name> on <type> { ... }`:

```hbr
repo {
  condition assigned_to_my_agent on post_assigned {
    assignee.identity == automation.agent.identity
  }
}
```

A bare identifier inside a Trigger or Condition body references a named
Condition and splices its predicates into the conjunction:

```hbr
automation assigned_tug {
  trigger on post_assigned {
    assigned_to_my_agent
    labels contains "urgent"
  }
}
```

Rules:

- References resolve repository-wide across all loaded `.hbr` files, regardless
  of declaration order.
- A Trigger or Condition `on T` can reference a Condition `on S` only when
  every type in `T` is included in `S`.
- Named Conditions can reference other named Conditions. Harbor rejects cycles
  and reports the cycle path.
- Undefined references fail check time.
- Operator words and `on` (`in`, `not`, `contains`, `exists`, `absent`, `on`)
  are reserved and cannot name Conditions or other resources.

Named Conditions act as templates: selectors inside them resolve against the
Automation whose Trigger references them. One `assigned_to_my_agent` Condition
works for every Agent Automation in the Repository.

## Triggers

A Trigger declares its subject type and holds Trigger settings (`=`) and
Conditions:

```hbr
trigger on post_assigned {
  assigned_to_my_agent            # reference
  labels contains "urgent"        # predicate
  include_self_events = false     # trigger setting
}
```

`=` configures a property of the Trigger; predicate operators test the Event.

Every Trigger requires `on`, even when a referenced Condition implies the Event
type, so the subscription is visible without chasing references.

A Trigger with no settings or Conditions can omit braces.

```hbr
trigger on repo_push
```

Any statement in the body, including `include_self_events`, requires braces.
`hbr config fmt` normalizes `trigger on repo_push {}` to the bodyless form.

Trigger settings:

- `every` sets the interval for a [scheduled Trigger](automations.md#recurring-checks).
- `include_self_events`: whether the Automation can match Events caused by its
  own Runs. Defaults to `false`.

Multiple Triggers act as alternatives (OR):

```hbr
automation responder {
  trigger on post_assigned {
    assigned_to_my_agent
  }

  trigger on post_actor_mentioned {
    mentionedActor.identity == automation.agent.identity
  }
}
```

Use separate Triggers to combine different Event types with different
predicates.

## Context requirements

A predicate's left side refers to the Event subject declared by `on`. Selectors
on the right side refer to the evaluation context. A Condition using
`automation.*` selectors requires an Automation in scope.

Harbor infers context requirements statically:

- At the definition site, Harbor validates selector names and records the
  context required by the body and its transitive references.
- At each use site, Harbor verifies that the site supplies the required
  context. Triggers supply `automation`. Referencing a Condition whose context
  requirements exceed what the site supplies fails at check time with
  provenance pointing to the predicate that introduced the requirement.

## Event schemas

Subject fields available to predicates, grouped by Event type. Every Event type
carries the top-level `actor`: the Actor that caused the Event.

`repo_push`:

- `ref.name`, `ref.ref`: pushed ref.
- `ref.objectOid`, `ref.commitOid`: pushed object and commit OIDs.

Example:

```hbr
trigger on repo_push {
  ref.name == "refs/heads/main"
}
```

`post_assigned`:

- `post`: the Post after Assignment. Use the top-level `assignee` object for
  the assigned Actor Identity.
- `assignee`: the Actor assigned to the Post.

`post_created`, `post_metadata_updated`, `post_anchors_updated`,
`post_header_updated`, `post_closed`, `post_reopened`:

- `post`: the Post after the change.

`post_tag_added`, `post_tag_removed`:

- `post`: the Post after the change.
- `tag`: the Tag added or removed.

`post_link_added`, `post_link_removed`:

- `post`: the Post after the change.
- `link`: the directed Link added or removed.

`post_message_created`, `post_message_edited`:

- `post`: the Post, including `post.assignee` when assigned.
- `message`: the Message, including `message.author`.
- `references`: parsed Message references, when available.

`post_reference_added`, `post_reference_removed`:

- `post`: the Post, including `post.assignee` when assigned.
- `message`: the Message that owns the reference, including `message.author`.
- `reference`: the resolved reference added or removed, including
  `reference.kind`, `reference.rawText`, `reference.targetId`,
  `reference.targetRepo`, `reference.targetUrl`, `reference.startByte`,
  `reference.endByte`, and `reference.status`.

Harbor emits reference Events only for resolved references. For one Run per
Agent and Message, use `post_actor_mentioned` and match
`mentionedActor.identity == automation.agent.identity`. For occurrence-level
matching, match `reference.kind == "actor"` and `reference.targetId` on
reference Events. Actor handles inside Markdown inline code or fenced code
blocks are ignored.

`post_actor_mentioned`:

- `post`: the containing Post.
- `message`: the Message in which the Actor became mentioned.
- `mentionedActor`: the resolved Actor, including `mentionedActor.id`,
  `mentionedActor.identity`, `mentionedActor.handle`, and
  `mentionedActor.kind`.
- `references`: every resolved matching Actor-reference occurrence and its byte
  location. Code-quoted handles are omitted.

For `run_result_set`, match `run.id`, `run.displayId`, `run.type`, `run.status`
and `run.attempts`. Harbor includes `run.resultArtifactId` for a result with
an Artifact. For Automation Runs, use `run.automationId` or `automation.id`.
The Event includes `automation.name` and `automation.type` when available.
It omits the result summary, metadata and Artifact contents.

`run_lifecycle`:

- `run`: the Run snapshot, including `run.id`, `run.displayId`, `run.type`,
  `run.status`, `run.previousStatus`, `run.retryOfRunId`, `run.reasonCode`,
  `run.reasonMessage`, `run.attempts`, `run.maxAttempts`, `run.automationId`,
  `run.eventId`, `run.eventType`, `run.checkoutCommit`, and `run.workspaceRef`
  when known.
- `automation`: the Automation associated with the Run, when known. Always
  includes `automation.id`; includes `automation.name` and `automation.type`
  only when the Run payload captured an Automation snapshot.

Example:

```hbr
trigger on run_lifecycle {
  run.eventType == "post_assigned"
  run.status == "failed"
}
```

Persistent Agent thread Events (`agent_thread_created`, `agent_thread_resumed`,
`agent_thread_retired`, `agent_turn_completed`, `agent_turn_failed`,
`agent_turn_canceled`, `agent_thread_compacted`):

- `thread.id`, `thread.agentIdentity`, `thread.ownerActorId`,
  `thread.scopeKind`, `thread.scopeId`, `thread.generation`,
  `thread.provider`, `thread.providerThreadId`, and `thread.lastUsedAt`.
- `run.id` and `run.attempt` for Run-backed Events.
- Terminal turns expose `usage.finalActiveInputTokens`,
  `usage.contextWindowTokens`, `usage.initialActiveInputTokens`,
  `usage.contextGrowthTokens`, and `usage.processedTotalTokens` when known.
  `processedTotalTokens` is cumulative work, not active context.
- Compaction exposes `compaction.source`, `compaction.outcome`, and optional
  `compaction.beforeActiveInputTokens` and `compaction.afterActiveInputTokens`.

Example matching completed persistent turns whose active context reaches a
threshold:

```hbr
scope = agent_thread
trigger on agent_turn_completed {
  usage.finalActiveInputTokens >= 100000
}
```

`config_applied`, `config_apply_failed`:

- `config`: Repository Configuration apply state, including
  `config.sourceCommit`, `config.configTreeOid`, `config.profileVersion`,
  `config.status`, and `config.appliedAt`.
- `diagnostics`: failure details on `config_apply_failed`.

Example:

```hbr
trigger on config_apply_failed {
  config.status == "failed"
  diagnostics exists
}
```

`automation_created`, `automation_updated`, `automation_deleted`:

- `automation`: the Automation snapshot, including `automation.id`,
  `automation.displayId`, `automation.name`, `automation.enabled`,
  `automation.type`, `automation.managedBy`, `automation.sourceKey`,
  `automation.triggers`, and `automation.maxAttempts`.

Example:

```hbr
trigger on automation_updated {
  automation.managedBy == "file"
  automation.type == "agent"
}
```

`agent_created`, `agent_updated`, `agent_deleted`:

- `agent`: the Agent snapshot, including `agent.id`, `agent.identityId`,
  `agent.displayId`, `agent.name`, `agent.displayName`, `agent.backend`,
  `agent.model`, `agent.threadMode`, `agent.threadScope`,
  `agent.threadGeneration`, `agent.managedBy`, and `agent.sourceKey`.

Example:

```hbr
trigger on agent_updated {
  agent.managedBy == "file"
  agent.backend == "codex"
}
```

`environment_created`, `environment_updated`, `environment_deleted`:

- `environment`: the Environment configuration snapshot, including
  `environment.id`, `environment.displayId`, `environment.name`,
  `environment.image`, `environment.managedBy`, and `environment.sourceKey`.

Example:

```hbr
trigger on environment_updated {
  environment.managedBy == "file"
}
```

`environment_instance_created`, `environment_instance_started`,
`environment_instance_stopped`, `environment_instance_deleted`:

- `environmentInstance`: the Environment snapshot, including
  `environmentInstance.id`, `environmentInstance.displayId`,
  `environmentInstance.repositoryStorageId`,
  `environmentInstance.environmentId`, `environmentInstance.environmentName`,
  `environmentInstance.image`, `environmentInstance.status`,
  `environmentInstance.workspaceRef`, `environmentInstance.containerId`,
  `environmentInstance.containerName`, `environmentInstance.runtimeBackend`,
  `environmentInstance.ownerType`, `environmentInstance.ownerId`,
  `environmentInstance.scopeKind`, `environmentInstance.scopeId`,
  `environmentInstance.actor`, and `environmentInstance.instanceKey`.
- `environment`: the Environment configuration summary associated with the
  Environment, including `environment.id`, `environment.name`, and
  `environment.image`.

Example matching started manual sessions for one Environment configuration on
`main`:

```hbr
trigger on environment_instance_started {
  environment.name == "go"
  environmentInstance.ownerType == "manual"
  environmentInstance.workspaceRef == "refs/heads/main"
}
```

Example reacting to deleted ephemeral Automation-owned Environments:

```hbr
trigger on environment_instance_deleted {
  environmentInstance.ownerType == "automation"
  environmentInstance.scopeKind == "event"
}
```

See [Automations](automations.md) for full payload shapes. Paths spell payload
fields verbatim, including camelCase fields such as `references[].targetId`.

## Static checking

`hbr config check` validates Conditions in two phases and attaches source spans
to every diagnostic.

At the definition site, Harbor checks every named Condition and Trigger body
against its declared subject type, even if unreferenced:

- Unknown subject type.
- Unknown path for the declared subject type (for unions, a path missing from
  any member).
- Unknown selector.
- Operator and value type mismatch (`in` without a list, `contains` on a
  non-array field, `exists` with a value).
- Empty named Condition: a `condition` block must contain at least one
  predicate or reference. Bodyless form is allowed only on Triggers.

At the use site, Harbor checks each reference for compatibility:

- Subject mismatch: the Trigger's types are not all included in the referenced
  Condition's types.
- Context mismatch: the referenced Condition requires context the use site does
  not supply.
- Undefined reference.
- Reference cycle.

## Compilation

Harbor compiles Conditions into runtime match policies:

1. Splices Condition references into a flat conjunction per Trigger.
2. Materializes the Trigger's `on` declaration into one Event subscription per
   type in the union, each carrying the compiled Conditions.
3. Erases referenced Conditions' `on` clauses after static compatibility
   checks succeed.
4. Maps predicates to wire-format match operators on payload paths.
5. Preserves Automation-relative selectors as selector references (such as
   `$automation.agent.identityId`) and resolves them when each Event is
   matched.

Wire-format operator mapping:

| Predicate      | Match policy    |
| -------------- | --------------- |
| `==`           | `equals`        |
| `!=`           | `notEquals`     |
| `in`           | `in`            |
| `not in`       | `notIn`         |
| `contains`     | `contains`      |
| `not contains` | `notContains`   |
| `exists`       | `exists: true`  |
| `absent`       | `exists: false` |

`hbr config preview` hashes resolved Condition content into each referencing
Automation, so editing a shared Condition appears as a change to every
Automation that uses it.

## Related

- [Automations](automations.md): Trigger fields, Event payloads, and Automation
  resources.
- [The `.hbr` language](hbr-blocks.md): general `.hbr` syntax.
