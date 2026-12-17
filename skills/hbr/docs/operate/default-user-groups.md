# Default enrollment and membership

Enrollment adds a User to a Group, a named set of Identities that can receive
a Grant. Use this guide to choose enrollment for new Users, invite people to
explicit Groups and remove membership durably.

## Choose enrollment

Without an explicit enrollment selection, Harbor uses these rules:

| Entry point | Enrollment |
| --- | --- |
| Operator creates User metadata with `hbr admin users add` | Shared users Group (`default`) |
| Operator creates User metadata with `hbr admin users add --skip-default-group` | No role membership or role Grant |
| Operator issues an administrator invitation | Users and administrators Groups |
| Capability-scoped invitation, including an offer for every current Repository | Only the invitation's bounded dependent Grant; no global role |
| Account creation with `hbr users add --group` (repeatable) | Exactly the selected Groups |
| Explicit Group invitation (`hbr users invite --group`, repeatable) | Exactly the selected Groups, together |
| Existing-Identity account preparation or recovery | Preserve prior membership, including explicit opt-out or removal |
| `hbr users add --kind service --group ...` or Settings service creation | Exactly the selected Groups; no token or dependent Grant |
| Retained capability API service creation or first token | Only scoped dependent service access; no role enrollment |
| Login, initialization or restart | No enrollment or Grant repair |

You can select an existing host-owned Group for future enrollment with
`hbr admin users enrollment-group`. This installation-wide setting requires
`authority.defaults.manage`. It takes precedence for future Operator-created
User metadata and browser invitation acceptance. Explicit Group invitations join
exactly the Groups selected by their issuer.

Enrollment in the selected Group adds membership only. It creates no baseline
or administrator Grant. An unavailable selection causes failure; Harbor never
substitutes another Group. `--skip-default-group` bypasses automatic enrollment.
Changing the selection leaves existing Users unchanged.

See [future enrollment](repository-roles.md#future-enrollment) for selection
commands. Use the reviewed [upgrade procedure](repository-roles.md#upgrading-installed-human-accounts)
for installed human accounts and [rollback procedure](repository-roles.md#credentials-and-rollback)
for role migrations.

## Understand shared roles

The users Policy (`group_default`) supplies shared resource reads and ordinary
content writes. It also allows Repository creation and Automation execution.
Shared reads include Run lists, details and logs. The administrator
Policy (`admin_group_default`) includes that baseline, explicit administration,
Environment read/control, Run retry/cancel and Automation list/read permissions.
Workspace execution access belongs to administrators rather than every User or
restricted invitee.

Account administration requires `users.manage`; an account's historical
administrator flag supplies no permission. Group membership never gives Operator
access to the server host. Capability-scoped invitations and retained service
delegation stay within explicit content and Run-management bounds, excluding
workspace control and permission administration.

Capability-scoped invitations remain outside both global roles unless enrollment
is explicitly selected. An offer for all current Repositories is still bounded;
it does not authorize global membership. A nonadministrator invitation must prove
that every selected Group path fits its offered ceiling. Otherwise acceptance
fails without creating an account or adding membership.

Administrators have both shared memberships. Their Policy also includes the
users baseline. Removing only users membership therefore leaves baseline access
through the administrator role. Inspect independent Grants when checking effective
access.

## Choose who can start Automations

The built-in `default_user_group` Grant gives people and Service accounts in
`default` the `group_default` Policy across current and future Repositories.
With `automation.execute`, a member can start manual Runs of existing
Automations. Events from that member, including Post assignments, can trigger
Runs without approval. Members with both `automation.execute` and `run.read`
can also approve held Runs.
Execution permission alone does not allow listing or configuring Automations.

Check both the Grant and the credential. A Grant narrowing can exclude
execution even when the Policy allows it. Full account tokens follow live
permissions. A restricted token must also select `automation.execute` for the
target Repository. With only Post access, an assignment can succeed while
the Run [waits for approval](../reference/configuration-delivery.md#approve-a-held-run).
Harbor refuses a manual Run without execution permission.

For a Service account that needs only specific Repositories, grant access
there instead of enrolling it in `default`. Once the account has access,
issue a [restricted account token](../authentication.md#personal-access-tokens).
For assignment and execution, select `post.read`, `post.assign` and
`automation.execute` together on the intended Repositories. Check
[effective access](../reference/authority-explain.md) with that credential.
Existing restricted tokens keep their selections. Creating a token never
changes Group membership.

## Invite people to explicit Groups

Use a saved CLI login with management permission for the selected host Groups,
or run this command on the server host with its private Operator socket.
For an installation whose socket is `/srv/harbor/operator.sock`, invite someone
to both built-in Groups:

```sh
hbr users invite --socket /srv/harbor/operator.sock --group default --group administrators
```

Give the returned invitation URL to the intended person. They accept it in the
browser and register a passkey. Each `--group` value is an exact host Group name
or full Group UUID. Group selection is required; this workflow has no implicit
default. Use only `--group default` for users membership without the administrator
role.

A fresh browser session can also send `action: "group-invite"` and a `groups`
array to `/-/account` with POST. This action requires management permission for
the selected Groups; other Administration actions still require `users.manage`.

Issuance and acceptance check the issuer's current `groups.manage` permission
for every selected Group, including credential limits and each Group's trust
source. Host Groups require server-wide permission; Repository-specific management
cannot manage them. Membership management does not separately require `users.manage`.

Revoking the issuer's supporting membership, disabling the account, removing a
selected Group or withdrawing its source prevents acceptance. The account,
passkey, session and all memberships succeed together. Failure leaves the
invitation unused and no partial account. Issuance does not freeze permission.

## Change or remove membership

Use [Group membership commands](authority-groups.md) to inspect and update the
host Group. Updates require `groups.manage` for that Group. An explicit member
list replaces the entire membership; inspect the current list and retain everyone
who should remain. Omitting the member list preserves it.

To remove the administrator role, remove administrators membership. Removing a
role leaves unrelated direct Grants and other memberships intact. Removing the
last administrator is allowed; the Operator can repair membership through the
private socket.

Membership removals survive login, recovery, initialization, restart and later
creation of other Users. Recovery remains Operator-only and preserves Identity,
permissions and memberships. Existing-Identity preparation also preserves explicit
opt-out and removal.

Harbor selects built-in Groups by stable ID, not display name. Renaming a Group
does not change enrollment. An unrelated Group named `default` or `administrators`
never substitutes for a built-in Group. Name collisions cause the whole operation
to fail and require Operator resolution.

Removed Groups and unavailable sources cause enrollment to fail. Removed or
revoked role Grants stay recorded and are never reissued by later enrollment.
Creating another User cannot restore a removed membership or Grant.

Policy edits affect current members within their Grants' existing issuance bounds.
Startup preserves Policy customizations. The explicit
[default-Policy reset](../reference/authentication.md#installation-default-administration)
replaces shared Policy definitions in place. It does not restore memberships,
revive Grants or expand old credential and delegation ceilings.
