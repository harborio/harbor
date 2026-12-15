# Agents

An Agent is Configuration for AI work in a Repository: a Backend, a model and
instructions. Every Agent has an Identity, so you can assign Posts to it,
mention it and grant it permissions. Use an Agent for work you want to start
again with the same instructions.

An Automation is configured work. It selects an Action and can run on demand
or after an Event. A Run is one execution of an Automation. Creating an Agent
alone starts no Run.

## Prepare the provider

A Backend is the program on the server host that runs the Agent's model.
Ask the Operator, who has shell access to that host, to install Codex or Claude
Code. The person supplying the provider account completes interactive sign-in
as the user that runs the Harbor server.

For Codex, run on that host:

```sh
hbr codex login
hbr codex status
```

For Claude, run there instead:

```sh
hbr claude login
hbr claude status
```

An Anthropic API key is another option. Its holder supplies it on standard
input with `hbr claude login --with-api-key`. Never put credential values in
Configuration or Post messages. Provider credentials stay on the host; the
Agent's workspace operations run in an Environment.
See [Backend settings and credential selection](reference/agents.md#backends)
for provider defaults and stored-key precedence.

A Secret is a named value Harbor stores encrypted and supplies to work.
Provider sign-in is separate from the [Secrets](secrets.md) your work needs,
such as a deployment token. The credential holder supplies those values.
An Agent can configure permitted Secret references, but cannot invent credentials
or retrieve stored values. A credential injected into an Agent-controlled
process is readable by that Agent.

## Create and select an Agent

Configuration is the `.hbr` files that declare how a Repository works.
For a Repository you maintain, save this complete example as `.hbr/agents.hbr`.
If `.hbr` already selects the profile version, keep that declaration in its
existing file instead.

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  agent coder {
    backend = codex
    prompt = "Inspect the assigned Post, do the requested work and report evidence."
    skills = [hbr]
    selected_skills = [hbr]
  }

  image work_image { source = "ubuntu:24.04" }
  environment work { image = work_image }

  automation coder_posts {
    trigger on post_assigned {
      assignee.identity == automation.agent.identity
    }
    trigger on post_actor_mentioned {
      mentionedActor.identity == automation.agent.identity
    }
    action = agent_run {
      agent = coder
      environment = work
      timeout = 30m
    }
  }
}
```

This Agent uses Codex's default model and the bundled hbr skill. To use Claude,
change `backend = codex` to `backend = claude`. The
[Agent reference](reference/agents.md#configuration) owns the model, skill,
prompt and conversation settings.

The Action selects `coder`; it supplies no `run_as`. The Automation supplies
the Environment and receives the Post context. Choose an Image with the tools
your project needs before asking for coding work.

Check local declarations, then commit and push them to your work branch:

```sh
hbr config check .hbr
```

Preview the committed candidate, replacing `product` and the ref with your
Repository and pushed branch:

```sh
hbr config preview --repo product --ref refs/heads/agent-setup
```

Follow your Repository's review and [Configuration apply process](configuration.md)
to make the declarations effective. A Git push alone does not apply them.
If preview skips permission declarations, ask someone with
`config.authority.preview` to check them before applying.

Inspect the applied Agent:

```sh
hbr agents ls --repo product
hbr agents show coder --repo product
```

Edit file-managed Agents through their declarations. For temporary command-managed
setup, the [Agent CLI reference](reference/agents.md#cli) gives the creation commands.

## Assign work or mention the Agent

A Post keeps discussion or work in a Repository. Assignment records who is
responsible; a Mention is a handle such as `@coder` in a Message.
For an existing Post, replace the example Post ID with yours:

```sh
hbr posts assign post-8f3a21bc --repo product --to coder
hbr posts comment post-8f3a21bc --repo product --body 'Please inspect the failure, @coder.'
```

Assignment creates a `post_assigned` Event. A new Mention creates a
`post_actor_mentioned` Event. Neither directly executes the Agent: an enabled,
matching Automation starts a Run. The example subscribes to both Events, so
either command can start work. Use one when you need one request.

Other Automations can use the same Agent with different Triggers or prompts.
The [Automation reference](reference/automations.md#triggers) owns Event matching
and prompt selection rules.

## Select permissions

An Identity is who acts; an Actor is that Identity acting in a Scope, such as
one Post. A Policy names permissions, and a Grant assigns a Policy to an
Identity, Group or Repository. The Repository grant bounds its Automations.
See [starting permissions](reference/authority-declarations.md#defaults-and-administration)
for a new Repository's Tug Grants.

An Agent Action acts as its selected Agent. A command Action selects an Identity
with `run_as`. For example, add this Automation inside the same `repo` block
to inspect the current Post list as `coder`:

```hbr
automation list_posts {
  run_as = coder
  action = command {
    environment = work
    command = ["hbr", "posts", "ls"]
  }
}
```

The Agent needs permission to read Posts. `run_as = repository` selects the
Repository's Grants; `run_as = caller` selects the manual caller and permits
no Trigger. Omitting `run_as` gives a command no Identity and no operations on
Harbor. Delivered inputs, including checkout and Event context, need no Grant;
subsequent Harbor operations need permission.

Selecting an Identity requires `identity.act`. Agents act as their
Repository-local Identities. See [Agent Identity](reference/agents.md#identity).

Run permissions only narrow after admission. Current Grants, Repository limits
and configured Policy restrictions all apply; the person causing the Event
does not lend their permissions. See the
[Automation Identity contract](reference/automations.md#identity) before changing
`run_as` or permission restrictions.

## Handle a refusal and inspect results

A refusal names the missing permission and prints a Grant request command.
Run that command with a concrete reason, then report the request on the working
Post. A Grant request allows nothing until someone holding the permission
approves it. Approval permits retry only within the Run's existing limits.
See [requesting a Grant](reference/authority-declarations.md#requesting-a-grant)
for recipient selection and decisions. For example, a Run acting as Repository
`product` requests dependency access for that Repository:

```sh
hbr grants request dependency-read --operation git.read --target-repo library \
  --recipient-repo product --reason 'Read the shared dependency'
```

Continue independent work while waiting. Never change credentials or Identity
to bypass a refusal. A command unavailable in Runtime needs its supported
placement; a Grant does not change command placement. Use
[Runtime access](reference/run-runtime.md) to distinguish those cases.

Inspect the Run's status, logs and result through the [Run reference](reference/runs.md).
For reused conversations, use the [thread inspection and retirement commands](reference/agents.md#inspect-and-retire-threads).
For a command-line agent you run yourself, see
[local skill installation](local-agent-skills.md).
