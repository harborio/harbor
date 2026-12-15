# Agent reference

An Agent is Configuration for AI work in a Repository: a Backend, a model, and
instructions. Every Agent has an Identity, so you can assign Posts to it,
mention it, and grant it permissions. This reference defines Agent fields,
Backends, persistent threads, and CLI commands. See [Agents](../agents.md) for
setup.

## Identity

Agents are repository-local named resources.

Fields:

- `id`: stable UUID-backed identifier.
- `identity_id`: stable linked Repository Identity identifier.
- `display_id`: typed short ID, such as `agent-8f3a21bc`.
- `name`: repository-local human-facing name.
- `repository`: Repository name or storage identity.
- `created_at`: creation timestamp.
- `updated_at`: last configuration update timestamp.

Names are the primary CLI handle. Harbor also accepts full IDs and typed short
IDs. Each Agent acts as its Repository-local Identity. Selecting an Agent for
an Automation requires `identity.act` for that Identity.

Agents declared in `.hbr` are file-managed. Their external name defaults to the
declaration binding. Set `name` to use a different external name while keeping
the configuration handle stable. See
[Identifiers and names](hbr-blocks.md#identifiers-and-names) for rename rules.

## Configuration

Agent fields:

- `backend`: `codex` or `claude`. Optional. When omitted, Harbor infers the
  Backend from `model` and otherwise uses `codex`. See [Backends](#backends).
- `model`: optional model name. Omit it to use the Backend's default model.
- `reasoning_level`: optional reasoning effort. Omit it to use the Backend's
  default. Accepted values depend on the Backend:
  - `codex`: `none`, `minimal`, `low`, `medium`, `high`, `xhigh`, `max`,
    `ultra`, and `persistent`; model support varies. Before a Run starts a
    turn, Harbor checks the model and effort against the Codex model catalog
    and reports supported values if the pair is unavailable.
  - `claude`: `low`, `medium`, `high`, `xhigh`, and `max`. Harbor rejects any
    other value when you save the Agent.
- `prompt`: source-valued base instructions for the Agent. In `.hbr`, this can
  be inline text or `file("path")`.
- `skills`: list of skill bindings made available to the Agent.
- `selected_skills`: list of skill bindings whose instructions Harbor includes
  in every turn. Every entry must also appear in `skills`.

## Backends

A Backend is the program on the server host that runs an Agent's model. Both
Backends run the model loop on the host and execute the Agent's work inside the
Environment. Provider credentials stay on the host.

| | `codex` | `claude` |
|---|---|---|
| Models | OpenAI models, such as `gpt-5-codex` | Claude models, such as `claude-sonnet-5-5`, or the aliases `opus`, `sonnet`, and `haiku` |
| Program on the host | Codex | Claude Code |
| Sign-in | `hbr codex login` | `hbr claude login` |
| Work in the Environment | Codex's own executor | Harbor's `bash`, `read`, `write`, and `edit` tools |

A model name selects its Backend. A name containing `claude`, or one of the
Claude aliases, selects `claude`. A name starting with `gpt-` or containing
`codex` selects `codex`. Set `backend` explicitly for a model name that matches
neither, such as a gateway alias. Harbor rejects a `backend` that contradicts
`model`.

An Automation's `model` overrides the Agent's model for its Runs. If that model
names the other Backend, those Runs use that Backend.

On the `claude` Backend:

- Harbor disables all built-in Claude Code tools and gives the Agent four tools
  that run in the Environment: `bash`, `read`, `write`, and `edit`. The Run
  fails before its first model call if Claude Code starts with any other tool.
- A `bash` command that exceeds its timeout is stopped in the Environment
  before the tool returns, so it cannot modify state afterward. An `edit` fails
  if the file changed after the tool read it.
- Claude Code starts without the server user's settings, hooks, instruction
  files, commands, or MCP servers.
- Harbor reads `AGENTS.md` from the workspace root (or `CLAUDE.md` if
  `AGENTS.md` is absent) and passes it to the Agent as Repository instructions.
- Configured skills are exposed through a `skill` tool that returns each
  skill's instructions and files.
- A persistent thread is a Claude Code session stored under the server user's
  Claude Code configuration directory.

### Claude sign-in

Run these commands on the server host as the user that runs the Harbor server:

| Command | Behavior |
|---|---|
| `hbr claude login` | Runs Claude Code's sign-in. Harbor does not read or store that login. |
| `hbr claude login --with-api-key` | Reads an Anthropic API key from stdin and stores it in `~/.hbr/claude/api-key`, readable only by the server user. |
| `hbr claude logout` | Removes the stored API key. It does not sign Claude Code out. |
| `hbr claude status` | Shows whether Claude Code is installed and signed in, whether a key is stored, and which credential Runs use. Never prints the key. |

A stored API key takes precedence. While one is stored, every Run on the
`claude` Backend uses it, and Harbor strips other Claude credentials from the
environment passed to Claude Code. Without a stored key, Claude Code uses its
own login, billing to that login's Claude subscription, API key, or cloud
provider.

The API key stays on the server host and never enters the Environment.

An Automation selects an Agent and supplies Event-specific instructions through
a prompt or [prompt template](prompt-templates.md). Selecting the Agent
requires `identity.act`; configuring the Automation requires
`automation.configure`. Configuration apply checks these permissions against
the applying Actor. Delivered checkout and Event inputs need no Grant; later
Harbor operations require permission. See
[Automation identity](automations.md#identity).

The Automation's Scope selects the execution Actor and conversation. The default
`event` Scope keeps separate Events separate. Explicit `post`, `artifact`, `branch`, or
`repository` Scopes reuse conversation state for the same Agent and resource.
One Agent can serve Automations with different Scopes. Directed delivery uses
the addressed Actor's Scope. Even with Event Scope, `--post` supplies Post
context and [`--artifact`](automations.md#scoped-scheduling) supplies Artifact
metadata to the prompt.

Conversation reuse requires the same Repository, Actor, Agent (or inline Action),
resolved Scope, and effective instructions and provider settings. Only named
Agents can share a conversation across Automations. Environment Scope controls
workspace reuse independently.

### Clear a conversation

Start a fresh conversation for an Agent in one Scope:

```bash
hbr agents clear tug --repo my-repo --post post-8f3a21bc
hbr agents clear tug --repo my-repo --scope branch --scope-id refs/heads/topic
hbr agents clear tug --repo my-repo --scope repository
```

`clear` retires all eligible conversation variants for the selected Agent and
exact Scope. Future matching Runs start fresh. Existing turns may finish;
Run history, audit records and workspace files remain. The operation requires
`thread.control`, works with file-managed Agents and is harmless when repeated.
Use `--post` for Post aliases; `--scope-id` takes the exact stored Scope ID.
For Repository Scope, omitting `--scope-id` selects the current Repository.

### Inspect and retire threads

A persistent thread is one conversation belonging to an Agent and a resolved
Scope. Harbor assigns it a stable `thread-...` ID distinct from its provider's
thread ID. Scope determines which work can share the conversation and does not
change when the thread is retired.

```bash
hbr agents threads ls --repo my-repo --agent tug
hbr agents threads ls --repo my-repo --post post-8f3a21bc
hbr agents threads ls --repo my-repo --scope branch --scope-id refs/heads/topic
hbr agents threads show --repo my-repo thread-12345678
hbr agents threads retire --repo my-repo thread-12345678
```

A thread is either **eligible** or **retired**. Eligible means available for
reuse when the Agent, Scope, and configuration match; it does not
mean currently running or selected by current configuration. Different
configuration variants can have separate eligible threads in the same Scope.

Retiring a thread excludes that exact thread from future selection. The next
matching Run creates a replacement with a new Harbor ID and provider
conversation in the same Scope. Retirement is permanent and idempotent:
retiring an older thread again never retires its replacement. Other
configuration variants, Agents, and Scopes are unaffected.

Runs already bound to a retired thread can finish on it. Retirement does not
cancel or start a Run, delete conversation history, change Agent configuration,
or affect Environment workspaces. It works on file-managed Agents. New threads
receive their normal Automation prompts, including any supplied Post history.
Explicit legacy ephemeral declarations do not appear in this inventory.

### Thread and turn events

Repository Events use the Harbor `thread-...` ID as the primary `agent_thread`
subject. Automation Scope `agent_thread` is available on Agent thread and turn
Event types so delayed evaluations can coalesce work for one conversation. The
`thread` payload contains `id`, `agentIdentity` (the named Agent or inline
Action slot), `ownerActorId`, `scopeKind`, `scopeId`, `generation`, `provider`,
`providerThreadId`, and `lastUsedAt`; retirement adds `retiredAt`. The provider
ID is an identifier, not a transcript or serialized state.

`agent_thread_created` follows a persisted first start. `agent_thread_resumed`
follows a successful provider resume and last-use update. When a stored
provider thread cannot be resumed, Harbor retires it with reason
`provider_unavailable` and starts a replacement with a new Harbor ID. Explicit
retirement emits `agent_thread_retired` with reason `explicit`; repeat
retirement emits no second Event. A provider start that fails before
persistence emits no thread Event and appears in Run lifecycle and logs. Ending
a Run does not stop a persistent thread.

`agent_turn_completed`, `agent_turn_failed`, and `agent_turn_canceled` carry
`run.id`, `run.attempt`, and `usage`. `usage.finalActiveInputTokens` is the
provider's last active-context input for the turn; `contextWindowTokens` is
included when reported. `initialActiveInputTokens` and `contextGrowthTokens`
describe that turn. `processedTotalTokens` is the cumulative processed count,
not active context size. Harbor omits unknown active-context measurements.
Replaying the same thread, Run attempt, and outcome does not duplicate the
Event. Each Event carries an `agent_thread` subject context; Run-backed Events
also carry an `origin` Run context and `run.id` / `run.attempt`. Harbor is the
Event Actor; `ownerActorId` identifies the Agent or inline Automation owner.
Follow the origin Run to inspect its Trigger and cause Events.

`agent_thread_compacted` records an observed provider compaction before the
terminal turn Event. Its `compaction.source` is `automatic` or `manual`, and
`outcome` is `completed`. The optional before value is the last active-input
sample before compaction. The after value requires a fresh `last` sample after
one compaction; total-only usage reports and consecutive compactions omit it.
Until a fresh sample arrives, terminal-turn final active input and growth are
also omitted. Compaction preserves Harbor thread identity. A manual maintenance
Action can publish this Event after persisting its result, emitting one
occurrence per compaction. Explicit legacy ephemeral declarations produce Run
logs and usage, without thread resources or thread-scoped Events. `run_lifecycle` and
`run_activity` remain available for Automation Triggers. Agent definition
Events describe configuration changes, not conversation activity.

`hbr agents threads ls` lists both eligible and retired threads by default,
newest activity first. Narrow or page results with `--status eligible`,
`--status retired`, `--limit` (default 50, max 200), and `--offset`. All three
thread commands accept `--json`. `show` returns the full Harbor ID, Agent
Identity, Scope, provider ID, configuration fingerprint, generation, and
lifecycle timestamps without fetching the provider transcript. Commands accept
full IDs and unambiguous prefixes.

Find Post-scoped conversations with `--post <post-ref>`, which accepts a full
ID, typed short ID, unambiguous prefix, or slug such as `'#my-task'`. Unknown
or ambiguous references fail instead of returning an unfiltered list.

Use `--scope` to filter by kind (`event`, `automation`, `post`, `branch`,
`run`, or `repository`), with optional `--scope-id` for an exact stored Scope
ID (for example, `refs/heads/topic` for branch Scopes). `--scope-id` does not
resolve aliases or prefixes; use `--post` for Post lookup. `--scope-id`
requires `--scope`, and `--post` cannot be combined with either. Scope filters
combine with Agent and status filters before pagination and include retired
threads unless `--status` excludes them.

API routes:

- `GET /{repo}/threads?agent=<name-or-id>&status=eligible&limit=50&offset=0`
- `GET /{repo}/threads?post=<post-ref>`
- `GET /{repo}/threads?scope=branch&scopeId=refs/heads/topic`
- `GET /{repo}/threads/{thread}`
- `POST /{repo}/threads/{thread}/retire`
- `POST /{repo}/threads/clear` with `{"agent":"tug","post":"post-8f3a21bc"}`
  or `{"agent":"tug","scope":"branch","scopeId":"refs/heads/topic"}`

Retirement requires `Content-Type: application/json` with an empty object body
(`{}`). List returns `{"threads":[...]}`; show and retire return one thread
record. Harbor rejects unknown and ambiguous IDs. Thread management commands
require repository thread permissions.

If a stored provider thread cannot be resumed, Harbor retires that thread,
starts a replacement with a new Harbor ID, and continues. Failures before
resume, while starting the replacement, or during the turn fail the Run.

The host Run queue serializes Runs that share a persistent Agent thread
identity so turns on the same provider thread never overlap. Runs for different
thread identities can execute concurrently.

Agent API list and detail responses expose `threadMode`, `threadScope`, and
`threadGeneration`. Unknown thread-selection fields are rejected. Optional
`reasoningLevel` appears in Agent create, update, list, and detail JSON. Set
`clearReasoningLevel: true` on update (or `--clear-reasoning-level` on the CLI,
matching `--reasoning-level`) to restore the Backend's default. Harbor rejects
invalid levels before saving.

## Configuration syntax

The `profile` block selects the `.hbr` language version; keep only one
`profile` declaration across `.hbr/`. This self-contained example uses the
bundled `hbr` skill and an inline prompt. Save it as `.hbr/agents.hbr` and run
`hbr config check .hbr`.

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  agent coder {
    backend             = codex
    model               = "gpt-5-codex"
    reasoning_level     = high
    prompt              = "Inspect the assigned Post and report evidence."
    skills              = [hbr]
    selected_skills     = [hbr]
  }

  image work_image { source = "ubuntu:24.04" }
  environment work { image = work_image }

  automation post_coder {
    trigger on post_assigned {
      assignee.identity == automation.agent.identity
    }
    action = agent_run {
      agent = coder
      environment = work
    }
  }
}
```

To use Claude, set `backend = claude`, `model = "sonnet"`, and
`reasoning_level = high`. Provider sign-in on the server host is still
required. An Agent Action acts as the selected Agent's Identity and sets no
`run_as`.

Directory files share one namespace without imports; file and stdin inputs are
self-contained. `prompt = file("./agents/coder.md")` reads instructions
relative to the declaring file. Applying Configuration pins those instructions
for subsequent Runs.

A `skill` block takes exactly one source. The `hbr` binding is reserved and
predeclared, so Repositories cannot declare or shadow it. Opt an Agent into the
built-in skill by listing `hbr` in `skills` (and optionally `selected_skills`);
Agents that omit it receive no built-in skill.

- The predeclared `hbr` binding selects the `hbr` skill embedded in the running
  `hbr` binary, stored under the symbolic `builtin:hbr` identity so upgrading
  `hbr` upgrades the skill for later Runs.
- `url` accepts canonical `github.com/OWNER/REPO//PATH@REV` specs and GitHub
  `tree` URLs. A `blob` URL must end in `SKILL.md`. During apply, Harbor
  resolves the revision and stores the canonical source with its immutable
  commit. The target directory must contain `SKILL.md`.

See [The `.hbr` language](hbr-blocks.md) for general syntax.

## CLI

Inspect both file-managed and CLI-managed Agents, or create CLI-managed Agents
imperatively.

In a Repository named `demo`, create a command-managed Agent and Automation:

```sh
hbr agents add coder --repo demo --backend codex \
  --prompt 'Inspect the assigned Post and report evidence.'
hbr images add work --repo demo --source ubuntu:24.04
hbr automations add post_coder --repo demo --type agent --agent coder --image work \
  --on post_assigned --prompt 'Inspect the assigned Post.'
hbr agents ls --repo demo
hbr agents show coder --repo demo
```

`--image work` gives the Automation its own inline Environment configuration.
Pass `--environment <name>` instead to select an existing named Environment
configuration. To use Claude, change `--backend codex` to `--backend claude`.
Omitting `--model` uses the Backend's default. Select conversation Scope on
the Automation. Pass `--prompt-file <path>` to read instructions from
a local file instead of `--prompt`.

Assign an existing Post to the Agent:

```sh
hbr posts assign --repo demo post-8f3a21bc --to coder
```

Assignment records responsibility and emits a `post_assigned` Event. Matching
Automations start Runs; assignment alone does not execute work.
