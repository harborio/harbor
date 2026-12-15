---
name: hbr
description: Use the hbr CLI and server to work with Harbor Repositories, Configuration, Agents, Automations, Runs, Posts, Environments, Secrets and Sync targets. Use when a request involves Harbor operations or the hbr CLI, console, Configuration or Git/HTTP services.
---

# Harbor

Harbor hosts Git Repositories, runs work in Environments and keeps collaboration
in Posts. Events start Automations; Configuration declares how a project works.
Read the [overview](docs/overview.md) and [glossary](docs/glossary.md) for the model.

Use the installed `hbr` CLI. Inspect the actual Post, Assignment, linked requests
and workspace before acting. Follow project instructions and your role prompt
for responsibility, review and shipment. This skill grants no permissions.

## Capabilities and boundaries

Use Harbor to inspect and change code, discuss work, configure Agents and
Automations, run commands, manage Environments and publish Artifacts within your
assigned Scope and effective permissions. Check `hbr help --json` when command
availability or placement is unclear. Command availability is not permission.
Read [command discovery](docs/reference/cli-command-discovery.md) and
[Run access](docs/reference/run-runtime.md) before diagnosing a refusal.

Respect refusals and placement requirements. Never change credentials or Identity
to bypass a refusal. Follow the refusal's Grant request instructions; continue
independent work while a decision is pending.
See [Policies and Grants](docs/reference/authority-declarations.md).

Ask a person for decisions your instructions reserve for them, interactive
sign-in, credential values, or actions requiring their host access or permissions.
A person with the required permission can approve or deny a Grant request.
Do not ask them to run setup that your permissions and placement already permit.

## Route the task

Read only the guidance needed for the task. Paths below are relative to this
skill directory, not the workspace. The installed and Run-provided skill includes
the complete authoritative `docs/` tree from its Harbor binary, usable offline.
When reading this file in the Harbor source tree, use the repository-root `docs/`.
Start at the [documentation index](docs/README.md) for other tasks, or search
and read bundled pages from any terminal with `hbr docs`.

- Preserving work between Runs, reply placement, branch handoffs and
  review checkout preparation:
  [Agent workflows](docs/agent-workflows.md). Publish replies explicitly
  with `hbr posts comment`.
- Create, clone, inspect or push a Repository: [Repositories](docs/repositories.md).
- Discuss and assign work: [Posts](docs/posts.md). Format replies and evidence:
  [Message formatting](docs/reference/posts.md#message-formatting).
- Track a branch, snapshot, review or complete it: [Branch posts](docs/branch-posts.md).
  Keep repository-specific review and shipping rules in repository instructions.
- Declare durable resources or diagnose Configuration ownership:
  [Configuration](docs/configuration.md) and [The .hbr language](docs/reference/hbr-blocks.md).
  Change file-managed resources through their owning declarations.
- Choose Events, run work or inspect outcomes: [Events](docs/events.md),
  [Automations](docs/automations.md) and [Runs](docs/reference/runs.md).
- Set up an Agent or its provider: [Agents](docs/agents.md).
- Configure compute, background processes or Endpoints:
  [Images and Environments](docs/images-and-environments.md) and
  [Environment reference](docs/reference/environments.md).
- Docker availability, development/testing, executable staging and bind-mount troubleshooting:
  [Managed Docker HOWTO](docs/operate/managed-docker.md).
- Supply credentials or SSH keys: [Secrets](docs/secrets.md) and
  [server-held SSH keys](docs/operate/environment-ssh-agent.md).
- Mirror or push to another Git server: [Sync and Mirror](docs/sync-and-mirror.md).
- Sign in or troubleshoot connection selection: [Signing in](docs/authentication.md)
  and [local installation](docs/operate/local-installation.md).
- Install or refresh this skill for a local agent:
  [local agent skills](docs/local-agent-skills.md). Start a new session after updating.
