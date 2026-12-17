# Harbor documentation

Harbor is one place to run the whole life of a software project: its code,
the compute that builds and runs it, and the conversation between the people
and Agents who work on it.

Start with the guides, in order. Use the reference when you need an exact
field, value or command. Read the operate pages if you run a Harbor server.
Browse these pages in Harbor at `/-/docs/`, or read and search them offline with
`hbr docs`.

Every term is defined in the [glossary](glossary.md).

## Guides

Read the [overview](overview.md) first. Then:

1. [Repositories](repositories.md): create a Repository, clone it and push.
2. [Posts](posts.md): ask for work, discuss it and record what happened.
3. [Branch posts](branch-posts.md): track a branch from first push to merge.
4. [Events](events.md): choose what starts work and inspect its outcome.
5. [Automations](automations.md): run a command or an Agent when an Event
   happens.
6. [Agents](agents.md): set up an Agent and give it work.
7. [Images and Environments](images-and-environments.md): prepare Images, then start
   and resume work in Environments.
8. [Configuration](configuration.md): declare how a Repository works in
   `.hbr` files.
9. [Secrets](secrets.md): store a value and supply it to a Run.
10. [Sync and Mirror](sync-and-mirror.md): push to another Git server, or keep
    a read-only copy of one.
11. [Users, Identities and Actors](actors.md): who can act, and as what.
12. [Signing in](authentication.md): accounts, passkeys and command line
    login.
13. [Editor support](editor-support.md): syntax highlighting for `.hbr`
    files.
14. [Using Harbor from a local agent](local-agent-skills.md): install the
    hbr skill for a command line agent.
15. [Agent workflows](agent-workflows.md): replies, branch handoffs and review checkouts.
16. [Share access between Repositories](cross-repository-access.md) with Grant requests or Configuration.

## Reference

Code and collaboration:

- [Posts](reference/posts.md)
- [Mentions and delivery to an Actor](reference/post-actor-delivery.md)
- [Assignment receipts](reference/assignment-receipts.md)
- [Artifacts](reference/artifacts.md)
- [Web addresses and formats](reference/web-resources.md)

Automation:

- [Automations](reference/automations.md)
- [Automations made by command](reference/automation-configuration.md)
- [Events](reference/events.md)
- [Conditions](reference/conditions.md)
- [Concurrency rules](reference/concurrency-rules.md)
- [Webhook Actions](reference/webhook-automations.md)
- [Runs](reference/runs.md)
- [Inside a Run](reference/run-runtime.md)
- [Agents](reference/agents.md)
- [Prompt templates](reference/prompt-templates.md)

Compute:

- [Images](reference/images.md)
- [Environments](reference/environments.md)
- [Environment command JSON output](reference/environment-json-output.md)
- [Published container images](reference/oci-publications.md)
- [Secrets](reference/secrets.md)

Configuration and permissions:

- [Configuration delivery and recovery](reference/configuration-delivery.md)
- [The `.hbr` language](reference/hbr-blocks.md)
- [Policies and Grants](reference/authority-declarations.md)
- [Explaining a permission decision](reference/authority-explain.md)
- [Authentication and access](reference/authentication.md)
- [Git credentials](reference/git-credentials.md)
- [Command discovery](reference/cli-command-discovery.md)

## Operate

- [Install a server](operate/local-installation.md)
- [Administer a server](operate/server-administration.md): accounts, permissions,
  browser notifications and internal error reporting.
- [Administer the database](operate/database-administration.md)
- [Default enrollment and membership](operate/default-user-groups.md)
- [Group membership and permissions](operate/authority-groups.md)
- [Repository role setup, upgrades and rollback](operate/repository-roles.md)
- [Give access to a Repository](operate/repository-access-workflows.md)
- [Environment access for signed-in Users](operate/authenticated-environments.md)
- [Managed Docker for an Agent Environment](operate/managed-docker.md)
- [Use server-held SSH keys](operate/environment-ssh-agent.md)
- [Retry and cancel Runs](operate/run-control.md)
