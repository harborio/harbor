# Authenticated Environment access

An Environment is one running, writable place where a person, a command or an
Agent works. Use this guide to authorize access and work in an Environment
through a signed-in browser or CLI.

## Rights and scope

Environment permissions are independent of Repository content access. Account
administrator status does not grant Environment access or OS Operator access.

| Permission | Allows |
|---|---|
| `environment.read` | List and inspect Environments, Environment configurations, Services, volume metadata, processes and Endpoints. |
| `environment.manage` | Start, resume, stop, remove and reconcile Environments. Starting also requires `git.read`. |
| `environment.enter` | Run commands, connect, use SSH, attach, read Service logs, mutate Services and quiesce an Environment. |
| `environment.expose` | Create and release Endpoints, subject to provider and ownership constraints. |
| `environment.configure` | Create, replace, update idle timeout and remove CLI-managed Environment configurations. |

Each operation also requires `environment.read`. Collection and Environment
configuration reads require Repository-wide read permission. A concrete
Environment accepts an exact or own-Environment read Grant. Start, resume and
Repository reconciliation require Repository-wide management permission.

The first four permissions select `environment` in a Policy.
`environment.configure` selects `repository` and grants no execution permission.
It is independent of `environments.manage`, which controls file-managed
Environment configurations. Change file-managed configurations in their owning
`.hbr` files. Ordinary Environment configuration writes cannot bind host
Secrets or configure managed privileged Docker.

When a User starts a manual Environment, Harbor issues an exact starter Grant
for `environment.read`, `environment.manage`, `environment.enter` and
`environment.expose`. Managing another User's Environment does not grant entry.
An entry holder can delegate entry to that exact Environment through a Grant;
there is no separate entry-sharing command.

Entering a Run-started Environment as another Actor requires `identity.act`
for the Run's Identity. The Run's own Actor, with the same Identity and Scope,
uses ordinary `environment.enter`. Credential limits still apply.

## Select your own Environments

A Policy can select `environment.id`, `environment.repository.id`,
`environment.actor.id` and `environment.starter.id`. The following complete
Configuration declares a Policy for entry to the caller's own Environments:

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  policy own_environment_entry {
    actions = ["environment.read", "environment.enter"]
    allow on environment {
      environment.repository.id == self.id
      environment.actor == "actor"
    }
  }
}
```

This declaration alone grants nothing. Assign the Policy to an approved
recipient through [Policies and Grants](../reference/authority-declarations.md).
It covers manual launchers and Run Actors without granting collection reads.
`environment.starter == "actor"` also selects the caller's own Environments.
Missing ownership evidence never matches an actor or starter condition.

## Sign in and work

Use [Signing in](../authentication.md) to select your server and approve a CLI
login. Browser sessions and new interactive CLI logins use current account
Grants. Explicitly scoped credentials also keep their saved limits; later
Grants do not widen them. Replace a credential whose limits exclude a needed
operation. Signing in again does not supply a missing Grant.

For a Repository named `project` with an existing Environment configuration
named `development`, run:

```sh
hbr auth status
hbr env ls --repo project
hbr env ls --repo project --all
environment=$(hbr env start development --repo project --ref main)
hbr env show "$environment" --repo project
hbr env exec "$environment" --repo project -- pwd
hbr env connect "$environment" --repo project
```

Exit the interactive shell before continuing. Listing defaults to your own
Environments; `--all` includes other Environments you can read. Detail output
names the starter and admitted entry callers. Every entry admission records an
Event before opening its transport.

Stop and resume the same Environment:

```sh
hbr env stop "$environment" --repo project
hbr env start "$environment" --repo project
```

When a maintainer resumes an Environment, Harbor preserves its original starter,
Identity and entry permissions. See the
[Environment lifecycle](../reference/environments.md#what-each-environment-status-allows)
for state restrictions, retained data and removal. Follow the
[Environment guide](../images-and-environments.md) for Services and exposure.
The server Operator configures an exposure provider before you create Endpoints.

## Identity and access inside the Environment

A manual Environment acts as the User who starts it, within its Repository.
Posts and Messages name that User and show the Environment name and audit ID.
Git uses the User's [commit identity](../actors.md#git-commit-identity).

The Environment keeps the starting login's limits, including Repository
restrictions, without its expiry. Harbor checks the User's current Grants for
each operation. Removing access or stopping the Environment ends access from it.
Restarting it does not transfer ownership to the person who restarts it.

For SSH, register keys on your own account using the
[account SSH-key workflow](../reference/environments.md#ssh-and-editor-access).
Key registration alone grants no Environment access. SSH still requires live
read and entry permissions and supported Environment initialization.

## Resolve a refusal

Check the selected server and credential with `hbr auth status`. Ask an Actor
who holds Grant-management permission for the missing permission on the intended
Repository or exact Environment. Keep read, management, entry, exposure and
configuration Grants separate according to the work you approve. Use temporary
Grants when access has an end date. Edit file-managed Grants in their owning
Configuration.

Expired or revoked credentials and disabled accounts fail authentication.
Ordinary requests check live permissions, including during streams. A saved
credential limit can still deny an operation that current Grants allow.
Unknown or unavailable remote routes fail differently from denied permissions;
a new login does not add an unsupported route.

Access from inside a Run has its own placement and permission limits. Human
control permissions do not enable Run runtime lifecycle changes, Environment
configuration, Service mutation or interactive exec. Follow the refusal's
instructions and [Inside a Run](../reference/run-runtime.md); preserve Run
runtime placement and credentials.

Provider administration and installation-wide reconciliation belong to the OS
Operator. The private Operator socket stays local to that Operator; never proxy
it to Users or mount it into Agent Environments.

## Browser terminal

Choose **Open terminal** on an Environment list or detail page to open a login
shell. A Run page offers the same control after its Environment is prepared,
including when the Run fails. You can also open `/{repo}/environments/{id}/terminal`.

Browser entry follows the permissions above. Harbor records an
`EnvironmentEntered` Event before opening the connection.

The terminal resizes with its pane. A brief network interruption reconnects to
the same shell for up to two minutes. Reloading opens a new shell.
