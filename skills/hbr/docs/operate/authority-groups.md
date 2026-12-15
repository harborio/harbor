# Group membership and permissions

A Group is a named set of Identities that can receive a Grant. Use Groups to
manage shared access: a Grant assigns a Policy, and membership selects who can
use it. Membership alone supplies no permissions or sign-in credentials.

## Choose ownership

A Group belongs either to the server or to one Repository. Its ownership is
permanent. Its stable identity is `group-<UUID>`; renaming it preserves that ID.
Repository ownership identifies who manages the Group, not where its Grants
allow access. A Group owned by `people` can receive independent Grants for
other Repositories.

Group records include their source, revision, provenance and complete membership.
Members identify existing host Users by installation ID and Identity ID.
Group membership supports Users only; Groups cannot nest. Handles and usernames
are not Identity IDs. Creating or editing a Group does not create an account.
See [account administration](server-administration.md) for accounts and Service
accounts, and [enrollment](default-user-groups.md) for invitations and future
membership selection.

## Inspect and replace membership

Use a saved CLI login with `groups.manage` for the owning Repository, or the
private Operator socket on the server host. An Operator has host shell access;
Group membership never supplies that access. These commands are unavailable
inside a Run.

This example assumes an existing Repository named `people` and two existing
Users. The account lookup commands below also require server-wide
`users.manage`; `groups.manage` does not supply it. If you lack that permission,
ask an account administrator for the existing Identity IDs and skip the first
three commands. Replace the sample IDs before running the membership commands.
Test against disposable data first.

```sh
hbr users ls
hbr users show alice --json
hbr users show bob --json
alice_id=11111111-1111-4111-8111-111111111111
bob_id=22222222-2222-4222-8222-222222222222
hbr groups --repo people add contributors --member "$alice_id" --member "$bob_id"
hbr groups --repo people ls
hbr groups --repo people show contributors --json
hbr groups --repo people update contributors --member "$bob_id"
hbr groups --repo people show contributors --json
```

`add` prints the new typed ID. Other mutations are silent on success unless
you request JSON. Inspect the record's ID, owner, source and membership before
editing. `--member` replaces the complete list; retain everyone who should remain.
Omitting `--member` on update preserves membership. To empty and then retire
this example Group:

```sh
hbr groups --repo people update contributors --member ''
hbr groups --repo people rm contributors
```

Omit `--repo` for host-owned Groups, even inside a checkout. To select a private
Operator socket explicitly, add `--socket /srv/harbor/operator.sock` to each
command, using your installation's actual path. Remote calls retain the signed-in
Actor and credential restrictions. Explicit socket calls use Operator permissions.

## Management boundaries

`groups.manage` authorizes metadata, membership and retirement against the
Group's owning Repository. A Repository-wide rule permits creation. A rule for
an exact Group ID permits edits only to that Group; it cannot create a replacement.
Host Groups require server-wide `groups.manage`, optionally restricted to an exact
Group ID, or Operator access. Repository-scoped permission cannot manage host Groups.

Change a file-managed Group in its owning `.hbr` file. Its source supplies no
management permission. Configuration applies use the source Repository's bounded
permissions.

Managing a Group supplies no data access, `grants.manage`, delegation allowance
or permission to manage another Group. Existing Policies, defaults and saved
credential limits do not gain `groups.manage` automatically.

Adding a member requires current management permission and containment of every
usable dependent issuance path. A refusal leaves membership, revision and audit
records unchanged; Configuration rejects the affected change. Removal and
retirement require management permission without new data issuance permission.

## Grant recipients and Scopes

A Group Grant normally selects members' default Actors. An Actor is an Identity
acting in a Scope. Membership never expands that Scope. Group recipients can
explicitly select exact `post`, `event`, `message` or `repository` Scopes, each
with its Repository and Scope ID. A declaration does not create a way to act
in that Scope; the caller must already support it.

Issuing a Group Grant separately requires current `grants.manage`, operation
and target bounds, and sufficient credential permissions. A source Repository
needs issuance permission for every target Repository. Owning the Group supplies
no cross-Repository issuance rights. Group Grants cannot pass management onward.

A dependent Grant must fit its entire recipient declaration within its issuer's
recipient bound. Either of these bounds can support a user-only Group:

- The same stable Group ID, with Scopes containing the child's Scopes.
- An explicitly permitted `identity_kind = "user"` selector, with Scopes
  containing the child's Scopes.

Both bounds default to default Actors. An exact Identity or Actor bound cannot
contain a mutable Group by listing today's members. `identity_kind` is an
issuance bound only, never an executable Grant recipient. See
[Policies and Grants](../reference/authority-declarations.md) for management
rules and target restrictions.

For example, `people` owns `contributors`. Independent Grants permit content
writes in A, B and C, and reads in D. No Grant selects F. Membership makes those
four Group paths usable; it adds no F path. A manager of `people` need not manage
A through D, but adding a User must preserve containment of all four issuance paths.
An Alice-only Actor bound cannot support that arrangement, even while Alice is
the sole member.

## Declare membership and access together

Configuration is the Repository's `.hbr` files. This complete example declares
one Group and a read Policy in the anonymous source Repository Scope. Replace
the sample UUID with an existing User Identity ID. Save the file as `.hbr/groups.hbr` in the
source Repository.

```hcl
profile { version = "hbr-blocks/v2" }
repo {
  group contributors {
    members = ["11111111-1111-4111-8111-111111111111"]
  }
  policy reader {
    actions = ["git.read"]
    allow on repository { repository.id == self.id }
  }
  grant team_read {
    policy = reader
    recipient { group = contributors }
  }
}
```

Check locally, then preview the committed candidate on the intended branch:

```sh
hbr config check .hbr
hbr config preview --repo people --ref refs/heads/group-permission-guide
```

Use your actual Repository and candidate ref. Preview needs permission to inspect
permission declarations; skipped declarations are incomplete validation. Follow
[Configuration](../configuration.md) to apply the reviewed candidate.
The source Repository needs independent bounded Grant-management permission;
the file cannot authorize its own assignment.

`members` contains local User Identity IDs. Harbor supplies the installation ID
and validates each current User. `members = []`, or omitting `members`, declares
an empty Group. This differs from CLI update omission, which preserves members.
`--config` on Group commands accepts one complete Group declaration.

The bare `contributors` value selects the Group binding in this Configuration.
A quoted Group value selects a full stable UUID, never a name. Removing and
recreating a Group allocates a new ID. Existing Grants remain pinned to the old
ID; they cannot follow the recreated binding. Replace the Grant binding or select
an explicitly reviewed ID to change that assignment.

For exact scoped recipients, add `scope` blocks inside `recipient`. Use full
Repository and Scope IDs. For other recipient forms, named Repository bindings,
Automation-bound Agent Scopes and qualified exports, see
[the `.hbr` language reference](../reference/hbr-blocks.md). Do not mix subject
selectors or combine `members` with `member` blocks.

Each recipient selects one subject: `user`, `group`, `repository` or `agent`.
User selectors contain local User Identity IDs. Repository selectors use a full
storage UUID or a named `repo` binding with `repository_id` in the supplied tree.
Quoted Group and Repository values always select IDs. Direct User assignments
need external management permission containing that User and Scope.

Users default to default Actors and can select one exact supported Scope.
Agents require a supported Scope and an existing Automation association.
Unquoted `id = all` is reserved for explicitly Automation-bound Post/Event
templates; quoted `id = "all"` selects an exact ID. Automation `permissions`
infers its execution recipient. Repository recipients cannot carry Actor Scopes.
The same subject forms apply to management bounds, without onward management.
Qualified membership and Identity/Actor recipient fields remain readable and
exportable.

## Remove access durably

Removing Alice stops subsequent protected Group operations, including Git
publication. This includes requests admitted before removal that commit afterward.
Independent direct Grants and other memberships remain effective. Check those
paths before concluding that Alice has lost all access.

Retirement or source distrust disables the Group paths. Recreating the same name
restores none of the old assignments. Removed and revoked Grants remain recorded
and are never reissued by membership edits. Expired, distrusted or otherwise
invalid supporting Grants remain unusable. Restored support must satisfy current
membership and recipient containment.

Membership removal survives login, recovery, initialization and restart.
Configuration retries do not replay committed membership changes; Harbor rejects
stale deliveries. At use, a member must still be a current host User. Each request
checks live permissions and credential restrictions. A new membership cannot
widen a saved credential limit.

For shared reader, contributor and maintainer bundles, scoped role setup and
rollback, see [Repository roles](repository-roles.md). Follow that guide to replace
broad default membership with reviewed access to selected Repositories.
