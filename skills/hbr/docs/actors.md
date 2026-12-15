# Users, Identities and Actors

An **Identity** is who acts: a User, a Service account or an Agent. An **Actor**
is that Identity acting in a **Scope**, the piece of work it acts on.
Use this guide to understand who receives permissions and whose name appears
on work.

A **User** is a person with an account on a Harbor server. A **Service account**
is an account for an external program that signs in with an access token.
An **Agent** is Configuration for AI work in a Repository: a backend, a model
and instructions. Every Agent has an Identity, so you can assign Posts to it,
mention it and grant it permissions. See [Agents](agents.md) to configure one.

## Stable Identity and work Scope

A handle is the name of an Identity. Harbor records the Identity's owner,
installation or Repository ID, and stable identity ID. Renaming a handle keeps
that Identity and its permissions.

Alice normally acts through her installation Identity in default Scope.
Tug working on one Post and Tug working on another Post are two Actors of the
same Repository Identity. Reading or commenting on another Post keeps the
executing Actor's Scope.

A **Run** is one execution of an Automation. It records the executing Actor
and the Automation that started it. Restarting or retrying a Run preserves
that Actor.

## Permissions and credentials

A **Policy** names permissions. A **Grant** assigns a Policy to an Identity,
a Group or a Repository. Harbor uses the same permission model for Users,
Service accounts and Agents.

Every operation checks current Policies, Grants and relationships. Adding
permissions can enable access during a Run; removing them can revoke access.
Credential limits further restrict that access. Changing an Identity's
permissions does not widen an existing credential's limits.

A Repository can receive a Grant that bounds its Automations. It is neither
a login Identity nor a Git author. See
[Policies and Grants](reference/authority-declarations.md) for permission
rules and explicit assignments.

## Account administration

Use [Signing in](authentication.md) for registration, CLI login and credentials.
The [account and Group workflow](operate/server-administration.md#account-and-group-workflow)
owns invitations, membership changes and Operator recovery. Recovery restores
sign-in to the same User without changing permissions. Group membership grants
ordinary Harbor permissions; it does not grant OS Operator access.

The [service-account guide](operate/server-administration.md#browser-invitations-and-service-accounts)
describes service creation and credential management.

[Repository permission defaults](operate/server-administration.md#source-ownership-and-targets)
select the Policy assigned to new Repositories. Existing Grants keep their
Policy IDs. Editing a shared Policy affects its current recipients; selecting
a different creation default affects future assignments. Removing a default
Grant stays removed across restart.

## Git commit identity

Commits made in Runs and User-owned Environments use the display name shown in
Posts, falling back to the handle. Both author and committer use that name.
An Agent's address is `<handle>+<short-Agent-ID>@hbr.local`, with the existing
eight-character Agent ID. A User's address is `<handle>+<User-ID>@hbr.local`,
with the full User ID. The ID stays the same when the handle changes.
Repository Runs use `Harbor <harbor@hbr.local>`. Runs without an Identity keep
their Run author. Existing commits retain their recorded identities.

In a Repository checkout, inspect the recorded author and committer of the
latest commit:

```sh
git log -1 --format='author: %an <%ae>%ncommitter: %cn <%ce>'
```

For example, a commit made by the Agent `tug` with short ID `821ad1d1` shows:

```text
author: Tug <tug+821ad1d1@hbr.local>
committer: Tug <tug+821ad1d1@hbr.local>
```
