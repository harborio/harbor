# Policies and Grants

A Policy is a named set of permissions that selects operations on typed
objects. A Grant assigns a Policy to an explicit recipient: a Repository, a
User, a Group, an Agent, or an Actor. A Run acts as the Repository, an Agent,
its manual caller, or no one. Agent Grants remain bounded by the Repository
grant.

```hcl
policy repository_comments {
  actions = ["post.read", "post.comment"]
  allow on post {
    post.repository.id == self.id
  }
}
grant a_comments {
  policy = repository_comments
  recipient = repository("repo-8b3679ba-3534-489f-b74d-d2fc44e8a196")
}
```

Actions belong to the Policy. `allow on <type>` contains predicates only.
Predicates in one block combine with AND; multiple blocks offer alternative
selections. Each action applies to every compatible block and needs at least
one. Every block needs a compatible action. Unknown actions, unknown paths,
and incompatible declarations fail validation. To give two actions on the same
type different selections, put them in separate Policies and include both.
There are no `rule` wrappers or per-block actions.

An empty typed block selects all objects of that type, including future
objects. Omitting a Repository predicate selects all Repositories, including
future ones. Use `self.id` or an exact ID when you want narrow permissions.
Exact IDs identify one object incarnation; deleting and recreating a
same-named object does not transfer its permissions. Harbor normalizes full
typed UUIDs when compiling Policies and rejects internal selector markers in
string literals.

## Actions and destination types

| Type | Actions |
| --- | --- |
| installation | `repository.create`, `authority.defaults.manage`, `diagnostics.read`, `config.read`, `users.login.issue` (empty selection only; no predicates) |
| repository | `repository.lifecycle.read`, `repository.remove`, `repository.restore`, `repository.purge`, `service.privileged`, `event.read`, `event.submit`, `automation.list`, `automation.read`, `run.list`, `run.read`, `run.logs`, `run.retry`, `run.cancel`, `environment.configure`, `git.read`, `post.create`, `authority.read`, `policies.manage`, `grants.revoke`, `authority.explain`, `config.authority.preview`, `agent.read`, `agent.control`, `image.read`, `image.control`, `sync.read`, `sync.control`, `sync.execute`, `thread.read`, `thread.control`, `automation.execute`, `retention.read`, `retention.execute` |
| branch | `git.branch.create`, `git.branch.update`, `git.branch.delete`, `git.branch.force` |
| tag | `git.tag.create`, `git.tag.update`, `git.tag.delete` |
| post | `post.read`, `post.comment`, `post.assign`, `post.lifecycle`, `post.metadata`, `post.message.edit`, `post.link`, `post.snapshot` |
| artifact | `artifact.read`, `artifact.write` |
| group | `groups.manage` |
| automation | `automations.manage` |
| agent | `agents.manage` |
| image | `images.manage` |
| environment | `environments.manage`, `environment.read`, `environment.manage`, `environment.enter`, `environment.expose` |
| identity | `identity.act` |
| webhook_destination | `webhook.deliver` |
| secret | `secret.use` |

Creation checks permissions on an existing destination. `post.create` selects
the Repository. Artifact creation uses `artifact.write` over the Repository's
Artifact namespace; an exact existing Artifact or a relationship predicate
cannot authorize creating a new Artifact. Assignment and attachment operations
also check their existing destination and referenced resources at their owner
boundaries. Payload fields never supply relationship facts or creator identity.

For native webhooks, destination IDs are complete HTTPS URLs and Secret IDs
are exact Secret names. These are named selections rather than Repository
records; see [webhook Automations](webhook-automations.md) for the connection
boundary.

## Predicates

For every type, `<type>.id == "<id>"` selects an exact object and
`<type>.repository.id == "<repo-id>"` selects its Repository. A Repository
uses `repository.id` for its own ID. The Repository operand may also be
`self.id`.

Branch and tag selectors use full Git refs:

```hcl
policy branch_updates {
  actions = ["git.branch.create", "git.branch.update"]
  allow on branch {
    branch.repository.id == self.id
    branch.ref starts_with "refs/heads/"
  }
}
```

Branch and tag predicates support `ref ==`, `ref starts_with`, and one
`ref !=` exclusion. An empty branch or tag block covers the entire namespace.
Branch names have no special meaning for Git permissions. To select a subset,
use an exact ref such as `branch.ref == "refs/heads/release"` or a prefix such
as `branch.ref starts_with "refs/heads/experiments/"`. The CLI accepts
`--ref-prefix refs/heads/` for all branches and the same exact or prefix
subsets.

A new Repository receives permissions covering all its branches by default.
Its effective Repository grant bounds what it can grant to an Agent. Its
Policy selects all branches or a subset and the permitted actions. Ordinary
updates, force pushes, and deletion are separate actions. Multiple Grants can
combine to support one selection: an exact `release` Grant plus all branches
except `release` can support an all-branches Agent selection. Removing any
supporting Grant removes its share of access. Repository and recipient
restrictions apply to every supporting Grant.

To change an Agent's access, edit its owning `.hbr` Policy, preview the
candidate, and keep any intended restrictions. A Repository owner must grant
any missing Repository permission before an Agent can receive it.

A Git update alone does not apply `.hbr` Configuration. An apply request
selects the committed candidate; see
[Configuration delivery](configuration-delivery.md).

An Identity selection uses `identity.id` for an exact Repository-local Identity.
Selecting an Agent requires `identity.act` for that Identity.

Post and Artifact relationships come from durable Repository records:

| Path | Operator | Meaning |
| --- | --- | --- |
| `post.creator.id`, `artifact.creator.id` | `==` | Stable creator Identity ID |
| `post.creator.repository.id`, `artifact.creator.repository.id` | `==` | Creator Actor's Repository |
| `post.creator.groups.id`, `artifact.creator.groups.id` | `contains` | Creator User's current qualified Group membership |
| `post.artifacts.id` | `contains` | Artifact currently attached to the Post |
| `artifact.posts.id` | `contains` | Post currently attached to the Artifact |

Collection `contains` checks exact membership. Repeated conditions combine
with AND: requiring Groups A and B requires both. Missing creators, links, or
current Group records do not match. Harbor checks Group scope, membership, and
active trust at use. Metadata text, user-supplied labels, and remote payloads
never supply facts. Creator relationship predicates are unavailable for
`post.message.edit`, because its protected creator is the individual Message
rather than its parent Post.

`post.creator == "actor"` and `artifact.creator == "actor"` select the current
Actor's creations; `"identity"` selects its qualified Identity's creations.
These are distinct from an explicit creator ID. Protected-resource resolution
supplies creator evidence; callers cannot assert it. Collection listing
requires the collection's all-object read scope; a relationship predicate does
not imply list or count permission from individual readable objects.

```hcl
policy attached_artifacts {
  actions = ["artifact.read"]
  allow on artifact {
    artifact.posts.id contains "post-8f8eb1ce-0810-46af-8a4c-217bc75f62a4"
  }
}
```

## Shared composition and recipients

`includes = [repository_comments, branch_updates]` composes named Policies
from the same Configuration. Pinned full Policy IDs can also be included as
strings. Harbor resolves includes before delivery and rejects unknown
references and cycles. Grants reference shared Policies live rather than
copying rules: editing a shared Policy affects all current recipients.
Independent Grants remain additive.

A Grant uses `policy = <binding>` or `policy_id = "policy-<uuid>"`. Recipients
are `repository("repo-<uuid>")`, `user("user-<uuid>")`,
`group("group-<uuid>")`, or `actor("<versioned Actor JSON>")`. Explicit
recipient blocks within Repository declarations are also supported. A Grant
can name a declared Agent with `agent = <binding>`. Automations have no
Grants. Recipient, Policy, and source Identities are stable; names are
authoring bindings, not permissions. Foreign-Repository declarations resolve
from registered records.

`narrowing` uses the same `actions` and typed `allow` form as a Policy. A
Grant with `narrowing` receives the intersection with its shared Policy.
Harbor resolves `self` before computing that intersection.

When a Repository delegates permissions through Configuration, `self.id`
keeps the original Grant recipient on each supporting path. Running an
Automation in another Repository does not change that binding.

Creator Group `self.id` requires an original Group recipient. Creator
Repository `self.id` requires a Repository. Creator Identity `self.id`
requires an Identity or Actor. An incompatible binding cannot match.

Delegation requires a complete current supporting proof. Conditional parent
selections require the child to retain their relationship guards; an exact
object alone does not substitute for a mutable relationship guard. Removing a
supporting Grant, Policy, source trust, default assignment, or Group
membership removes dependent access. An independent surviving Grant still
provides its own access.

## Defaults and administration

A new installation initializes seven shared Policies once:

- `repository_self` supplies the original Repository's Git, Post, Artifact,
  and resource-configuration operations, Repository Secret control, webhook
  delivery to all destinations, and use of all named host Secret references.
  Repository Secrets use explicit `repo:` references; see
  [Secrets](../secrets.md). Actions are explicitly enumerated; Secret values
  are provisioned separately.
- `resource_read` supplies `git.read`, `post.read`, `artifact.read`,
  `run.list`, `run.read`, and `run.logs` across Repositories.
- `ordinary_write` supplies branch create/update/delete, tag create, Post
  comment/create/assign/lifecycle/metadata/message-edit/link/snapshot, and
  Artifact write across Repositories. It excludes branch force, tag
  update/delete, and direct permission, Automation, Agent, Image, and
  Environment administration.
- `repository_default` selects `repository.*` within the original Repository.
  It includes `secret.use` for that Repository's Secrets and grants no access
  to other Repositories.
- `repository_creator_default` selects `repository.*`. Each creator Grant
  restricts it to the newly created Repository.
- `group_default` includes `resource_read` and `ordinary_write`. It adds
  `repository.create` on the installation and
  [Automation execution](../operate/default-user-groups.md#choose-who-can-start-automations)
  (`automation.execute`) across current and future Repositories.
- `admin_group_default` includes `group_default` and every Repository
  operation, plus account administration and bounded human invitation rules.

`repository.*` includes every current and future operation whose target
belongs to a Repository. It excludes `service.privileged`, which requires an
explicit Grant, and never selects host Identities through `identity.act`. Host
Identity permissions select `@installation` and require an explicit Grant. It
also excludes installation operations such as `repository.create` and
`users.manage`. Select `repository.*` with `allow on repository`; the only
allowed predicate is the Repository ID:

```hbr
repo {
  policy tug_work {
    actions = ["repository.*"]
    allow on repository { repository.id == self.id }
  }
  grant tug_access { agent = tug policy = tug_work }
}
```

Each new Repository receives its own Grant of the selected default Policy.
`hbr repo add product --no-default-grant` leaves that contribution disabled,
and restarting Harbor preserves that choice. The creator's separate Grant
still applies. Starting Configuration cannot apply until the Repository holds
the permissions it needs.

Signed-in callers with installation permission `authority.defaults.manage` can update or delete
`repository_default`, and update or remove a Repository's default Grant with
`hbr policies` and `hbr grants`. Inspect Repository recipients with
`hbr grants ls --recipient-repo product`. A Repository cannot change its own
Repository grant or supplying Policy. Inspect its designated contribution with
`hbr grants defaults repository product`. Use `--enabled=false` to disable it
or `--suppressed=true` to suppress it. These controls require host
`authority.defaults.manage` and preserve the pinned Grant ID. They use `GET` or
`PUT /api/v1/administration/repository-default?repository=product`; `PUT`
accepts optional boolean fields `Enabled` and `Suppressed`, plus a `Grant` ID.
`--grant <grant-id>` pins an existing root Grant when none is designated; an
existing pinned Grant ID cannot be replaced.

Use `hbr grants defaults show` to inspect server creation defaults.
`hbr grants defaults set --policy <policy>` and
`hbr grants defaults set --creator-policy <policy>` select Policies for future
Repository creation without changing existing Grants. A creator Policy must
cover future Repositories: omit the Repository predicate instead of using
Repository `self.id`, because the recipient is the creating User. Harbor
rejects an incompatible creator selection before saving it. Host permission
holders retain management of Policies supplying existing Repository grants
after the future-creation setting changes.

Startup preserves customized Policies, Grants and credential limits.
When Harbor skips a customized `group_default`, the server log identifies the
Policy for review. Check its rules and includes before adding execution access.

Harbor separately protects the Repository's default branch (the bare
Repository's symbolic `HEAD`), including defaults other than `main`. Select
another default branch before deleting it. This protection applies to Git
pushes and Branch post cleanup even when a Grant allows deletion. Force push
is controlled separately.

To enable branch deletion in `ordinary_write`, update the Policy with a
complete `.hbr` declaration using `hbr admin policies update ordinary_write
--config <file> --db-path <host-database>`, keeping its other rules, includes,
and Grants. Add `git.branch.delete` only to the intended branch selections.
To overwrite all built-in Policy customizations with default definitions, run
`hbr admin authority reset-defaults`; see
[reset scope and limits](authentication.md#resetting-installed-default-policies).
Reset restores Policy definitions without recreating Groups or memberships.
Neither command widens existing credential limits.

Ordinary branch writes include `main`. Applying Configuration from `main` can
change permissions controlled by that Configuration, bounded by the source
Repository grant. It cannot expand that Repository grant.

Removed or revoked Grants and disabled or suppressed defaults stay recorded as
tombstones across restarts and later Repository creation. Startup never
repairs them.

[User registration](../operate/authority-groups.md) creates operator-local
account metadata with atomic default-Group enrollment and
`--skip-default-group`. Creating metadata does not authenticate requests as
that User. [Authentication](authentication.md) adds invitations, passkeys,
sessions, and service tokens. Removed Group memberships stay removed across
sign-in, restarts, and later creation.

## Giving access

Any Actor can give another Actor permissions they hold. Harbor checks
the full selection for a direct Grant, a Grant request decision and a
change to a Grant in Configuration. A command uses the caller's current
permissions within its credential and Run limits. Configuration uses
the Repository's permissions.

If you can comment only on Post A, you can share comment access to A.
Harbor refuses a Grant for B or for A and B together. Revoking or
expiring the Grant that gave you A ends the access it supplied. An
independent Grant can still give the recipient access.

Recipients can share the permissions they receive. Each further Grant
still depends on the earlier Grants. Harbor refuses a Grant with more
than 1,024 supporting chains. Remove redundant Grants before retrying.

`authority.read` allows inspection, `policies.manage` controls shared
Policies and `grants.revoke` allows revocation of other issuers’ Grants.
See [server administration](../operate/server-administration.md) for
defaults and how to reissue suspended Grants.
See [Share access between Repositories](../cross-repository-access.md)
for command and Configuration examples.

Ordinary account, Group, Policy, and Grant administration uses the selected
running server. API callers enforce live Grants and credential limits;
`--socket` selects local Operator access. Source owners, recipients, and
targets remain separate. Offline repair commands live under `hbr admin` and
require explicit database paths. Runtime uses its pinned caller for public
administration operations and cannot select the Operator socket or open the
host database. See [server administration](../operate/server-administration.md)
for permissions, Policy ownership restrictions, and the API contract.

`users.manage` is server-wide account management permission; its target must
be `@all-repositories`. It grants no Operator access, Group membership
management, or permission delegation on its own. The shared administrator
role separately receives `groups.manage` and `policies.manage`
permissions.

## Runs, prepared pushes and inspection

Admission records the trusted Actor, selected Run Identity, and definition
lifecycle. Each request evaluates current Policies, Grants, and durable
relationships. Policy expansion, new independent Grants, attachments, and
Group membership take effect in an existing Run; tightening, unlinking, and
revocation remove dependent access immediately. Explicit credential rule and
path limits remain enforced, including an empty deny-all limit. Prepared Git
contexts keep the same Actor, binding, and explicit limits.

`hbr policies show` and `hbr grants show` display compiled selections and
stable references. Configuration export writes Policy-level actions and typed
predicates, and rejects selections it cannot represent without broadening
them.

`hbr grants explain` diagnoses the same current catalog and protected-resource
facts as enforcement. Matching and active support must come from the same
complete proof with its original `self`. Visibility filtering hides
unauthorized target metadata. Inspection never authorizes an operation,
bypasses Runtime placement, or substitutes for a current supporting proof.

Ordinary Repository resource projections and maintainer contracts live in
[Repository access workflows](../operate/repository-access-workflows.md).
File-source Configuration management permissions remain separate from these
ordinary operations.

## Requesting a Grant

A Grant request is a Grant in the `requested` state. It allows nothing until a
caller who holds its permissions approves it. Declined Grants allow nothing
either. Grant states are `requested`, `active`, `declined`, `revoked`, and
`expired`. Start time and expiry bound when an active Grant can be used.

Request a permission for yourself:

```sh
hbr grants request project-read --operation git.read --target-repo product \
  --reason 'Read the project dependency'
```

A refusal requests the exact refused operation and target for the refused
Agent, User, or Repository Identity. In an Environment a User starts, the
request names that User in that exact Environment. Approval permits retry
there, within its credential limits and frozen capabilities, without changing
Configuration. Other Environments and Identities gain nothing. Removing that
Environment revokes the Grant with the reason "the Environment was removed".
An optional expiry can end access earlier.

Configuration requests a missing permission for its Repository. A Run with
`run_as = repository` also requests for its Repository. Name your Repository
explicitly when requesting for it:

```sh
hbr grants request dependency-read --operation git.read --target-repo library \
  --recipient-repo product --reason 'Read the shared dependency'
```

Use `--policy <policy-id>` to request all the actions in an existing Policy
with one Grant request. The Policy supplies the targets. When requesting
for a Repository, `self.id` in a Repository predicate selects the recipient.
To reach another Repository, use a Policy that names its ID explicitly.

With `--operation`, use `--object` for one resource or `--ref` for one Git
ref. Set `--expires-at <UTC-RFC3339>` for an expiry. Requests have no
default expiry. For a host permission, use
`--target-repo @all-repositories`; for `repository.create`,
`authority.defaults.manage`, `diagnostics.read`, `config.read`, or
`users.login.issue`, use `--target-repo @installation`. A refusal prints a
request command with the refused permission and target filled in. Omit the
request name to generate a unique one, including when asking again after a
decline.

```sh
hbr grants ls --requested
hbr grants show grant-12345678
hbr grants approve grant-12345678
hbr grants decline grant-23456789
```

A decision reason is optional for both commands; add `--reason` to record one.
The original request reason remains unchanged. Grant requests require a
reason.

Share a Grant request on your working Post with a
[Grant embed](posts.md#grant-embeds), using Markdown image syntax with the
leading `!`:

```markdown
![Grant request](grant:grant-12345678)
```

Plain Markdown link syntax (`[Grant request](grant:grant-12345678)`) does not
render a Grant card.

By default, `hbr grants ls` lists all Grants you can inspect, in alphabetical
order by name. Use `--state` to select one current state. Choose `requested`,
`active`, `declined`, `revoked`, `suspended` or `expired`. For example, list visible requests
or inspect active Grants received by a Repository as JSON.

```sh
hbr grants ls --state requested
hbr grants ls --recipient-repo product --state active --json
```

With no matches, the table shows only its header and JSON returns `[]`.
`--state requested` includes your own visible requests even when you cannot
approve them.

`--requested` lists only Grant requests the caller can approve within its
current permissions and credential or Run limits. Members of `administrators`
see every approvable Grant request. A permission holder can approve their own
Grant request; there is no separate approval permission. Requesters can
inspect their Grants even without `authority.read`. JSON output includes the
state, reason, and recipient description. Table and detail output identify who
asks. A Grant declaration can set `reason`, and `grants add` and
`grants update` accept `--reason`.

Approval retains live supporting Grants. Revoking or expiring that support
removes the permission it supplied. Approval preserves credential,
Environment, and Run limits. The host permission history retains the request
and decisions, while the Grant keeps the original request reason. Grants
involving no Repository keep this history and command visibility, and record
no Event.
