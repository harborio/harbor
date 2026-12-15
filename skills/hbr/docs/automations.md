# Automations

An Automation is configured work. It names an Action and, optionally, the Events
that start it. Use one to run tests after a push, give an Agent work, or notify
another service.

An Action is what an Automation does when it runs: a command, an Agent,
a webhook, or a built-in operation. A Run is one execution of an Automation.
It has a status, logs, a result and Artifacts.

## First command Automation

From a Harbor checkout containing a Go project, create a command Automation
and run its tests:

```bash
hbr images add go --source golang:1.25
hbr auto add test --type command --image go -- go test ./...
hbr auto run test --ref refs/heads/main --follow
```

These commands create durable resources and execute tests. Use unused names
for an experiment. You need configuration and execution permissions, plus
available compute. See [Run inputs and permissions](reference/automation-configuration.md#run-inputs-and-permissions)
for the prerequisites and permissions the Run holds.

An Image is the starting state for an Environment. An Environment is one
running, writable place where a command or an Agent works.
The Image command records its source without pulling or publishing it.
The Automation selects its own Environment configuration through `--image`.
Sharing an Image does not share a live workspace.
See [Images and Environments](images-and-environments.md) for placement and persistence.

An Automation without Triggers runs on demand. For automatic work, follow
[Events](events.md) to choose an emitted Event, write Conditions and connect
it to an Action. That guide includes a complete push-triggered test declaration.

## Run an Agent from an Event

Select an existing Agent and Image to create a manual Automation:

```bash
hbr auto add ask_tug --agent=tug --image=base -- what is this repository about?
hbr auto run ask_tug --follow
```

`--agent` selects `agent_run` unless you explicitly select a conflicting type.
The words after `--` form a Go prompt template. Quote expressions so your shell
preserves them. `--prompt` and `--prompt-file` take literal text;
`--prompt-template-file` reads a template through the same renderer.
Trailing prompts cannot be combined with these prompt flags.

```bash
hbr auto add ask_post --agent=tug --image=base -- 'What is Post {{ .Post.ID }} about? Event {{ .Event.ID }}'
hbr auto run ask_post --post=first-task --follow
```

A manual Run records an Event and needs no Post. The Automation defaults to
`event` Scope, which selects its Actor and conversation. Supplying `--post`
adds context without changing that Scope. Referencing `.Post.ID` without Post
context fails with a missing-context error. See [prompt templates](reference/prompt-templates.md)
for Event fields and conditional context.

Use `--scope=post` on the Automation to reuse the same Agent Actor and
conversation across Events for one Post. `--scope=branch` and
`--scope=repository` select other reusable resources. Each Trigger must supply
the selected Scope. Use [clear](reference/agents.md#clear-a-conversation)
to start a fresh conversation while keeping Run history.

## Inspect an Automation and its Runs

Use `hbr auto show test` for the Trigger, Action, Command or Agent, and Environment.
Use `hbr auto show test -v` for expanded configuration and exact timestamps.
The CLI accepts `--type agent_run` for Agent Actions; `agent` remains an alias.

Automation creation prints its usable name. Updates succeed silently.
Starting a Run prints its typed handle. Inspect that handle with `hbr runs show`.
See the [inspection convention](reference/cli-command-discovery.md#human-inspection)
for headers, timing and structured output.

## Keep shared work in Configuration

Configuration is the `.hbr` files that declare how a Repository works.
An apply request installs them; see [Configuration](configuration.md).
Use it for work you want reviewed and shared.
Change file-managed resources in their owning declarations; commands remain
useful for experiments and manual Runs.

Run `hbr config check .hbr` before previewing and merging Configuration.
The [Configuration guide](configuration.md) covers installation and reconciliation.
The [Automation reference](reference/automations.md) owns fields, supported
Actions, execution identities and permissions.

Choose an Action for the work:

- Use a command for scripts and tests, as above.
- Use an Agent for work that needs a model and instructions. Follow the
  [Agent guide](agents.md) for setup and Post workflows.
- Use a [webhook](reference/webhook-automations.md) to send Event metadata to
  an HTTPS receiver.
- Use built-in operations for [retention](reference/automations.md#retention-action),
  [Sync targets and Mirrors](sync-and-mirror.md), or stopping a Post's
  Environment through the Automation reference.

## Inspect the result

```bash
hbr runs ls
hbr runs show <run>
hbr runs logs <run>
```

Replace `<run>` with the ID from the list. From outside a checkout, select the
Repository when listing Runs with `--repo <name>`.
`--follow` on the manual-run command streams logs and prints the final result;
Ctrl-C requests cancellation.

The [Run reference](reference/runs.md) covers results, Artifacts, retries and
cancellation. Run permissions follow the selected Identity and configured limits;
a Trigger does not grant permissions.

For checks at regular intervals, see [recurring checks](reference/automations.md#recurring-checks).
For repeated Events about one Post or branch, see
[scoped scheduling](reference/automations.md#scoped-scheduling).
For capacity shared across work, see [concurrency rules](reference/concurrency-rules.md).
These settings control when work can start; each Run still records its causes
and outcome.
