# Repository roles

A Repository role is a shared Policy, a named set of permissions. Use this guide
to assign roles to selected Users, upgrade installed roles or roll back an assignment.
A Grant assigns the Policy to a Group, a named set of Identities.
Membership supplies access only through that Group's Grants.
Account administrator metadata selects no Repository role.

## Choose a role

| Role | Access in each selected Repository |
| --- | --- |
| `reader` | Git, Posts, Artifacts, Runs, Environments, Automations and recorded Events; safe resource inspection |
| `contributor` | Reader access plus branch creation and updates, tag creation, Post contribution and Artifact writes |
| `maintainer` | Contributor access plus Run retry/cancel, Environment control and ordinary resource management and execution |

Environment control includes deletion and Service-volume replacement, as well as
start/stop, execution and Endpoints. Review that full scope before choosing
`maintainer`. Roles exclude Git force/delete, delegation, retention destruction,
trusted file-source `*.manage` permissions and host Secret or Identity binding.
Independent ownership checks still apply. See [Repository access workflows](repository-access-workflows.md)
for exact operations and [Run control](run-control.md) for read dependencies and credential selection.

The compatibility input `controller` selects the same Policy as `maintainer`.
Its stored name remains `repository_controller`. Changing the spelling leaves
Policies, Grants, memberships, restrictions and saved credential limits unchanged.
Role installation preserves existing definitions, edits and permanent removal
records. It never changes creation defaults or adds new operations to installed roles.
See [creation defaults](../reference/authority-declarations.md#defaults-and-administration)
for creator Grants and administrator permissions.

## Prepare a manifest

Use a saved CLI login with installation-scoped `authority.defaults.manage`.
The commands below select that login's server. For private Operator socket and
offline maintenance options, see [installation default administration](../reference/authentication.md#installation-default-administration).
Direct database administration is unavailable inside a Run.

1. Record the current Policies, Grants, membership, saved credential limits and
   future enrollment selection. Keep a coherent backup before retiring any Grant.
2. Resolve the active host source, installation and User Identity IDs from
   authorized records. Resolve each Repository's full storage UUID from its registry entry.
3. Allocate one new Group UUID and retain it for every retry. Select its complete
   membership, role and Repository list. List only direct Grants approved for later retirement.
4. Save the reviewed input as `migration.json`. Keep account exports and command
   output outside Git.

This complete example selects one User and two Repositories. Replace every UUID
with your reviewed IDs before running it. The source must already be active;
the target Repositories must already exist. The Group UUID is newly allocated.
An empty `Retire` list keeps every existing Grant.

```json
{
  "Source": "11111111-1111-4111-8111-111111111111",
  "Group": "22222222-2222-4222-8222-222222222222",
  "Name": "project-maintainers",
  "Members": [
    {
      "owner": "host",
      "installationId": "33333333-3333-4333-8333-333333333333",
      "id": "44444444-4444-4444-8444-444444444444"
    }
  ],
  "Role": "maintainer",
  "EnableRunControl": false,
  "Repositories": [
    "55555555-5555-4555-8555-555555555555",
    "66666666-6666-4666-8666-666666666666"
  ],
  "Retire": []
}
```

Names, short IDs and wildcard targets cannot replace full Repository UUIDs.
The manifest pins the Group's source, name, complete membership and assignments.
A mismatch requires explicit reconciliation. Reusing the same input selects the
same assignment IDs. Removed or revoked assignments stay removed; retries never repair them.
Edited Policy restrictions require separate review.

## Preview, apply and verify

1. Preview without changing permissions:

   ```sh
   hbr admin users migrate-group migration.json
   ```

   Inspect `Revision`, `Assignments` and every member's `Rights`, including
   `Before` and `After`. Confirm the exact recipients, operations and Repository selections.
2. Apply the reviewed establishment:

   ```sh
   hbr admin users migrate-group migration.json --apply > established.json
   ```

   Expect `"Applied": true` in `established.json`. Harbor repeats validation before
   committing. Membership and scoped Grants succeed together; existing direct Grants remain intact.
3. Verify signed-in workflows in every selected Repository and denial outside
   the approved scope. Use credentials whose limits cover those workflows.
   Follow the [access verification procedure](repository-access-workflows.md#verify-access)
   on disposable data before applying a production change.

The report compares permissions. It does not prove route availability, credential
access, browser behavior or signed-in acceptance. Check Group paths separately:
an independent broader content Grant can allow Git or Posts outside the selected
Repositories. Record that access separately; Run and Environment control must
remain within the approved selection.

## Retire replaced direct Grants

Retirement is optional and follows signed-in verification. Add the full UUID of
each approved superseded direct Grant to `Retire`, retaining the established input:

```json
"Retire": ["77777777-7777-4777-8777-777777777777"]
```

Preview, review the complete comparison, then attest completed signed-in verification:

```sh
hbr admin users migrate-group migration.json --phase retire
hbr admin users migrate-group migration.json \
  --phase retire --apply --signed-in-verified
```

Retirement requires established assignments. It removes only listed direct data
Grants for the manifest's members, owned by its host source and CLI owner.
It refuses management Grants, scoped Actors, dependent issuance ancestors and
rules whose complete targets exceed the replacement. Broader content Grants
need separate scope accounting and an approved replacement before retirement.
Identify each Grant individually; names or counts never select retirement targets.
Unlisted Grants and Policies remain untouched. Retirement and retries are atomic.

## Explicit Run-control upgrade

New maintainer definitions include `run.retry` and `run.cancel`. Startup and
ordinary migration retries leave installed Policies and Grant restrictions unchanged.

To upgrade an installed maintainer Group:

1. Copy its original reviewed manifest. Preserve the Group, source, name and
   complete membership. Set `Role` to `maintainer` and `EnableRunControl` to `true`.
   Include only Repository UUIDs approved for Run control.
2. Run the establishment preview and apply commands above. Review the reported
   added rights before applying.
3. Verify retry/cancel with signed-in credentials on disposable Runs in the
   selected Repositories, and verify denial elsewhere.

This explicit upgrade adds only the two operations to the selected Repository
rules and the selected Group's existing assignment restrictions. It preserves
unrelated Policy edits and is idempotent. Changed membership, removed/revoked
assignments and unrelated restriction differences cause refusal.

Harbor also refuses any expansion through unselected Grants, including transitive
Policy includes and Grants to other Groups or Identities. Reconcile those Grants
explicitly before retrying. Other maintainer Groups retain their assignment
restrictions; other Repositories receive no new control rules.

Run control also requires `run.read`. Browser and live CLI sessions use current
Group permissions. Scoped tokens retain their saved limits; select a replacement
`run-control` credential explicitly when a token's limits are insufficient.

## Add other management permissions

For other installed-role upgrades, create a dedicated Operator-owned Policy and
Grant per selected Group and Repository. Include only approved management operations
with exact Repository selections. Record both full IDs and never reuse the pair
for another recipient. Review the complete rules, recipient, ownership and restrictions.

Preserve every existing Policy and Grant unchanged. Editing shared Policies or
transitive includes can expand unrelated direct or Group Grants. The dedicated
addition avoids that expansion. It excludes retention destruction and leaves
saved credential limits unchanged. Use the ordinary [Policy and Grant commands](../reference/authority-declarations.md),
with the exact operations from Repository access workflows.

## Future enrollment

Role migration leaves future enrollment unchanged. Inspect the selection before
changing it:

```sh
hbr admin users enrollment-group
```

To select the established example Group, substitute its actual full UUID:

```sh
hbr admin users enrollment-group --group 22222222-2222-4222-8222-222222222222
```

This requires `authority.defaults.manage`. It selects an existing host-owned
CLI Group for future enrollment; it never migrates existing Users or repairs
assignments. Approve the installation-wide future scope before selecting a
maintainer Group. See [default enrollment and membership](default-user-groups.md)
for entry points, invitation limits, explicit Group invitations and membership removal.
The existing `default` Group and `group_default` Policy retain their all/future-Repository scope.

## Credentials and rollback

Personal, Service account and capability tokens retain their saved limits.
Browser and live CLI sessions use current Group permissions without another
login. Login cannot add permissions or enable an unsupported route. Credential
names do not identify live-session provenance.

1. Before retirement, remove only the new scoped Grants or new membership using
   [Group commands](authority-groups.md) and Policy and Grant commands. Retained
   direct Grants continue supplying prior access. After verifying those paths,
   remove the assignments saved by establishment (requires `jq`):

   ```sh
   jq -r '.Assignments[]' established.json | while IFS= read -r assignment; do
     hbr grants rm "$assignment"
   done
   ```

   This removes every assignment in that report. Select individual IDs instead
   when rolling back only part of its scope.
2. If future enrollment changed, restore the recorded previous Group separately
   with `enrollment-group --group`. Only when the previous selection was unset, run:

   ```sh
   hbr admin users enrollment-group --legacy
   ```

3. After retirement, use separately approved replacement Grant IDs with the recorded
   original Policies, recipients, restrictions and management/dependency bounds.
   Alternatively, restore a coherent pre-change backup during a coordinated outage.
   Keep Group Grants until replacement paths have been verified.

Removed Grant IDs are permanent. Never reuse them or rerun establishment to
resurrect access. Removing the upgrade's assignments revokes that Group path;
it does not undo shared Policy changes or independent Grants. Review all paths
when rolling back Run control. Avoid transient access loss by verifying replacement
paths before removing Group Grants.

## Upgrading installed human accounts

Upgrading installed human accounts preserves Identity IDs, passkeys, sessions,
disabled state and saved credential limits. Harbor converts generated private
administrator roots to shared roles while preserving unrelated Grants.
Dependent Grants retain their issuer, selection, expiry and issuance limits;
they still depend on the issuer's current membership. Private Policies remain
as records.

The upgrade refuses permission loss or reactivation of dormant dependent access.
Customized permissions outside the shared role require Operator reconciliation;
a failed upgrade leaves accounts and Grants unchanged. The shared administrator
Policy includes `users.manage` and preserves `event.read` and other installed
edits. Its unchanged stock delegation limits include `event.read`. Customized
delegation limits require reconciliation when they cannot preserve existing
delegation. Other default Policies remain unchanged.

Startup, login and recovery never repeat this conversion or restore removed
memberships. Removed built-in roles and conflicting names fail rather than
adopting unrelated Groups. Resolve conflicts through Operator access.

For explicit enrollment of an existing User, select its actual handle in place
of `alice`:

```sh
hbr admin users enroll-defaults alice
hbr admin users enroll-defaults alice --administrator
```

Both commands require installation-scoped `authority.defaults.manage`. The first
adds users membership; the second also adds administrators membership.
Use default enrollment and membership for shared-role selection and removal.
