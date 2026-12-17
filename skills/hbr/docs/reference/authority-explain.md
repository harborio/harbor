# Explaining a permission decision

`hbr access explain` inspects current access to one concrete operation and
destination. Use it to diagnose a refusal or check a destination before acting.
It uses the same live evaluation as enforcement, but it cannot authorize a
later operation, issue credentials, or replace checks when an operation runs.

An Actor is an Identity acting in a Scope. Omitting `--subject` explains the
established caller Actor, including its exact Scope.

## Choose the operation and destination

Use the operation named by the refusal. For command requirements, see
[command discovery](cli-command-discovery.md). The
[Policies and Grants](authority-declarations.md#actions-and-destination-types)
reference lists operations and destination types.

These examples use a Repository named `product` and an existing Post with the
slug `release-checklist`. Replace them with your Repository and Post. Examples
that select JSON fields require `jq`.

```sh
hbr access explain automation.execute --repo product
hbr access explain git.branch.create --repo product --ref refs/heads/work

post_id="$(hbr posts show release-checklist --repo product --json | jq -r '.id')"
hbr access explain post.comment --repo product --object "post-$post_id"

message_id="$(hbr posts show release-checklist --repo product --json | jq -r '.messages[0].id')"
hbr access explain post.message.edit --repo product \
  --object "post-$post_id" --message "message-$message_id"
```

Manual Automation admission uses `automation.execute` with a Repository target;
no `--object` is required. `automation.run` is a Run type, not a permission
operation. Use `hbr auto show --repo product <automation>` to inspect the
Automation. An allowed admission explanation does not confirm that its
execution binding or Environment prerequisites are ready. Group management
permissions alone do not grant Repository execution access.

Use full typed IDs or full stored UUIDs for objects and Messages. Names and
short prefixes do not prove existence. Harbor resolves the actual Post,
Artifact, Message ownership, and durable creator; supplied author metadata
never proves creator identity. Message edits select the containing Post with
`--object` and the Message with `--message`. Git destinations use full concrete
refs, including refs a create operation would add. Creator and ref-prefix
selectors appear symbolically in evidence and do not enumerate future objects.

`hbr access explain` supports data and Git operations, plus the Repository-wide
`config.authority.preview` and `authority.explain` checks. Configuration and
Grant management use separate boundaries and are not diagnosed here. Artifact
creation without an existing object is also outside this interface.

## Read an explanation and diagnose compound actions

Read `executionAccess` first. `allowed` and `denied` describe established self
access. `unavailable` means no execution was selected; it is not a denial. A
successful explanation can report denied access and still exit zero.

A force update needs both `git.branch.update` and `git.branch.force` on the
same destination. Check each requirement:

```sh
hbr access explain git.branch.update --repo product --ref refs/heads/release --json |
  jq '{executionAccess, reason}'
hbr access explain git.branch.force --repo product --ref refs/heads/release --json |
  jq '{executionAccess, reason}'
```

For a caller granted ordinary updates on `release`, without force permission,
the two commands print:

```json
{
  "executionAccess": "allowed",
  "reason": "current access allowed"
}
{
  "executionAccess": "denied",
  "reason": "current access denied"
}
```

The update explanation alone does not establish permission to force the update.
Linking Posts also requires checks on both destinations: explain each Post with
`post.link` and its own full ID.

When access is denied, read `reason`, `nextStep`, and the authorized
`evidence`. Ask a Repository maintainer to check the operation, destination,
selectors, revocations, and credential limits. Missing or redacted evidence
does not identify the cause. Follow the refused operation's Grant request
instructions; an explanation grants nothing.

A hidden or unknown target fails the diagnostic request:

```text
hbr instance returned 404 Not Found: Authority explanation unavailable
```

This response does not distinguish absence from lack of disclosure permission.
Do not shorten IDs or change credentials to work around it.

## Caller context and output

Omitting `--subject` selects the exact established caller Actor, including
Scope. An exact explicit self selection behaves the same way. An Actor with
the same Identity in another Scope is a different subject.

Inside a Run, Harbor derives the caller from the Runtime session and recorded
execution context. The explanation uses the recorded Run Identity, current
Grants, definition validity, expiry, credential rules, path restrictions, and
frozen Environment limits. It never substitutes another execution's
permissions.

In authenticated mode, ordinary self requests use the signed-in account Actor
and current permissions. Scoped tokens also enforce their saved read limits;
browser and live CLI sessions have no saved operation limits. Self explanations
of independently readable targets need no reauthentication, even after a
browser session's credential-editing window expires. Browser POST requests
require the configured Origin. Revoked or expired credentials cannot diagnose
access.

Without authenticated mode, ordinary self requests use the installation's Local
User with no Run context. An account administrator is not an OS-trusted
Operator.

Text and JSON output distinguish three layers:

- `repositoryDelegationLimit`: permissions the Repository may grant to its
  Automations, not Actor access.
- `policyApplicability`: candidate Actor and Policy catalog support, not
  execution access.
- `executionAccess`: `allowed` or `denied` for established self; `unavailable`
  when no execution is selected.

`callerContext` and `reason` explain that distinction. `evidence` lists
independently authorized Grant, Policy, and source IDs, symbolic rules,
authorized supporting Grant links, source trust, validity times, and match or
support status. Harbor omits match booleans when supporting domains are
unavailable. `selections` identifies authorized symbolic Automation Policy
selections, or the self caller's captured selections that remain current.
Missing or redacted evidence never proves absent support.

`correlationId` is a fresh opaque UUID for each successful response, not a
catalog revision or authorization token. `observedAt` is the server's
observation time. All successful HTTP responses set `Cache-Control: no-store`.
Harbor rechecks current permissions on every request without caching.

## Another subject and disclosure

`--subject` selects an Actor using exact versioned Actor JSON. It does not
establish a caller or prove that the selected Actor exists.

This example selects a Repository Agent in a Post Scope. Replace the example
IDs with stored IDs from your installation. Copy the exact Actor JSON from the
relevant Post Message or Run record, including Scope, instead of constructing a
subject from a handle.

```sh
hbr access explain post.comment --repo product \
  --object post-b2036942-762d-47b2-b05d-30066f0e219c \
  --subject '{"version":1,"identity":{"owner":"repository","repositoryId":"bc723601-8f1c-44bc-b745-755169c62cbe","id":"c45e3647-6bed-4506-8380-3d057921536a"},"scope":{"kind":"post","repositoryId":"bc723601-8f1c-44bc-b745-755169c62cbe","id":"b2036942-762d-47b2-b05d-30066f0e219c"}}' --json |
  jq '{executionAccess, reason}'
```

```json
{
  "executionAccess": "unavailable",
  "reason": "no execution selected; catalog applicability is not an access verdict"
}
```

Another-subject inspection reports authorized catalog applicability and
symbolic Automation selections only. Concrete execution access is `unavailable`
because no execution is selected. This is neither a Policy denial nor proof
that no execution can act. The interface does not select another Run or
Environment or disclose its captured context. Requests cannot supply execution
bindings, credential limits, caller facts, or creator facts, and cannot combine
several executions.

Self inspection of an independently readable target needs no diagnostic Grant,
even when the explained operation is denied. Visibility uses current Post,
Artifact, and Git read permissions and frozen restrictions, independently of
the operation being explained. Hidden targets and other subjects require
current Repository-wide `authority.explain` on **both** the subject's pinned
Repository and the target Repository before protected resolution. A host User
inspecting their own access is self and needs no host-domain Grant. Inspecting
other host-User subjects requires the local Operator command.

`authority.explain` is a distinct permission. `config.authority.preview` and
`policies.manage` do not imply it. Grant it explicitly when broader diagnostics
are needed.

Diagnostic permission discloses evidence only in authorized domains. Foreign
supporting paths, parent IDs, source facts, names, membership, and Policy
includes remain unavailable unless independently authorized. Host supplying
evidence is redacted on the ordinary Repository diagnostic path. Internal path
IDs are never returned. Unknown and forbidden subjects or targets return the
same `404` JSON error, `Authority explanation unavailable`, without existence
counts or detailed resolution errors. Transport placement and frozen transport
denials apply before diagnostics.

`--repo` selects the transport Repository. `--target-repo <exact-storage-id>`
selects a different target domain without bypassing Runtime placement, frozen
Repository restrictions, visibility, or diagnostic-domain checks.

## HTTP and local Operator inspection

The ordinary and Runtime endpoint is `POST /<repository>/authority/explain.json`:

```json
{
  "request": {
    "Operation": "post.comment",
    "Target": {"RepositoryID": "bc723601-8f1c-44bc-b745-755169c62cbe", "ObjectID": "b2036942-762d-47b2-b05d-30066f0e219c"}
  }
}
```

Optional `subject` uses the Actor JSON shape above. Optional `messageId`
selects a Message for `post.message.edit`. Omitting `RepositoryID` uses the
transport Repository's registered storage ID. Harbor rejects unknown top-level
fields. Hidden and unknown transport Repositories return the same unavailable
response.

For an authenticated query targeting another Repository, the transport
Repository also requires a current Repository-wide read or diagnostic Grant
within any saved token limits. Same-Repository queries use concrete-target
visibility, including object-scoped Post or Artifact reads. Harbor
independently checks both the target and diagnostic domains. Runtime permits
this read-only diagnostic endpoint under its frozen Repository-read capability;
current diagnostic permissions are checked in addition.

An Operator is whoever has shell access to the server host. With an existing
host database at `/srv/hbr/repos/hbr.db`, an Operator can inspect access
locally:

```sh
hbr admin authority inspect git.branch.update --db-path /srv/hbr/repos/hbr.db \
  --repo product --ref refs/heads/release --json
```

This command opens the host and Repository databases read-only. It never
migrates or initializes a store, and creates no keys, defaults, resources, or
audit records. It is unavailable in Runtime and has no remote Operator path. A
custom host database path must keep its Repository bundle directories beside
it.

`hbr grants explain` reports a server-backed **issuance** summary, and
`hbr admin grants explain` provides offline Operator issuance inspection. Those
commands inspect Grant issuance rather than concrete execution access. See
[Policies and Grants](authority-declarations.md).
