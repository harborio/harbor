# Server-backed administration

`hbr users`, `hbr groups`, `hbr policies` and `hbr grants` target the running
Harbor server selected by `hbr auth login [url]` or local Operator discovery.
Users and host Groups are server-wide; a checkout never selects their scope.
Ordinary commands need neither a Repository-store path nor a database path.
`hbr auth` manages CLI login, logout, status and Git credential integration.

## Connections and permissions

Use a saved User CLI credential for authenticated API access. A live CLI
session uses current Grants; a scoped access token also retains its saved
credential limits. Sign-in does not confer management permission. Passing
`--socket /absolute/path` uses OS-authenticated Operator access for that
command without changing the saved login. The socket's private-directory,
file-mode and peer-UID checks still apply.

Without a saved server target, `hbr` discovers the default local Operator
socket. See [installation selection](local-installation.md) for `--operator`,
alternate sockets and logout. There is no Operator fallback from a selected
User target. A missing server selection asks for login or a socket; a missing
or expired login asks for login; connection failures identify an unreachable
server; denials report permission and credential limits. A Run runtime uses
the same public operations with its pinned Actor and frozen execution limits.
It cannot select Operator. Placement is independent of resource scope and
grants no permission.

| Operation | Ordinary permission | Operator |
| --- | --- | --- |
| Create a User or Service account | Server-wide `users.manage`, plus management of each selected Group | Allowed |
| Manage another account's tokens | `users.login.issue` on `@installation`; restricted credentials and Run runtimes cannot export credentials | Allowed |
| Save account Group selection | Current `groups.manage` for every affected host Group, with the current selection revision | Allowed |
| Users list/show/disable | Server-wide `users.manage` | Allowed |
| Invite into Groups | Current `groups.manage` for every selected host Group; dependent issuance bounds also apply | Allowed |
| Recover an existing person | Unavailable through ordinary credentials | Required |
| Groups list/create | Source-wide `groups.manage` | Allowed |
| Groups show/update/remove | `groups.manage` on the owning source, optionally exact Group | Allowed |
| List or inspect all Policies and Grants | `authority.read` on the source owner | Allowed |
| Policy creation | Source-wide `policies.manage`; creates a definition, not access | Allowed |
| Policy update/remove | Same permission, same issuing Actor, and no supplying root or other issuer's Grant | Required for other issuers and root Policies |
| Give access or approve a request | Hold every selected permission within your credential limits | Root administration allowed |
| Update, revoke or remove your Grant | Hold the selected permissions and keep the same issuer and recipient | Allowed |
| Revoke or remove another issuer’s CLI Grant | `grants.revoke` on its source | Root administration allowed |
| Permission defaults show | `authority.defaults.manage` on the installation | Allowed |
| Permission defaults set | `authority.defaults.manage` on the installation | Allowed |

Harbor checks dependent Grants when you edit a Policy. Changing definitions used
by an Operator root or another issuer requires the private socket, except for
starting Policies and the designated Repository grants. Installation permission `authority.defaults.manage`
permits their administration through a signed-in session. A Repository cannot
change its own Grant or its supplying Policy. Harbor revalidates an Actor's own
dependent Grants when Policies change. Edit file-managed resources in their
owning `.hbr` files even through the socket. Source trust replacement remains
explicit offline maintenance. The issuer and recipient can list and inspect their
direct Grants without `authority.read`, including during suspension.
The first successful `hbr grants add --repo service` can register the
Repository’s CLI source. It gives the issuer no permission to manage
shared Policies or replace a distrusted source.

## Suspended Grants

Run `hbr grants ls --state suspended` to find suspended Grants. Check
the reason with `hbr grants show <grant-id>` or `hbr authority explain`.
A suspended Grant provides no access, even if the issuer now holds
the permissions through another Grant.

The original issuer can reissue the Grant if they hold every selected
permission. A different issuer must create a new Grant. For a Grant
managed by Configuration, preview and apply the issuing Repository’s
Configuration after checking that the Repository holds those permissions.

## Account and Group workflow

```sh
hbr users invite --group developers --group reviewers
hbr users ls
hbr users show alice --json
hbr users disable alice
hbr users recover alice --socket /srv/hbr/operator/control.sock
hbr groups add developers
hbr groups show developers
hbr groups update developers --member <full-user-id>
hbr groups update developers --member ''
hbr groups rm developers
```

Invitations require repeatable `--group`; acceptance creates an account,
passkey, session and the selected memberships atomically. Issuance and
acceptance both check current management permission and the invitation's saved
credential limits. Recovery accepts an enabled person's handle or User ID and
prints a short-lived link for the same account without changing its
permissions. Disabled accounts cannot sign in or use existing sessions or
tokens. Disablement preserves Identity, passkeys, memberships and Grants for
audit; it is not deletion. Offline repair is required to restore a disabled
account.

`--member` replaces the complete membership; omitting it preserves membership
on update. Group declarations through `--config` also replace the complete
list. Host User IDs in membership or configuration input are qualified by this
installation when no installation ID is supplied. File-managed Groups remain
immutable through these commands. Account JSON uses the `person` and `service`
kind values.

## Browser invitations and Service accounts

With current server-wide `users.manage` permission, open **Settings** from the
Repository home page. The administrators Group receives this permission through
its Policy and Grant; account metadata supplies no access.

Invitations enroll a new User with a passkey. Choose capabilities, Repository
Scope, an optional label and an acceptance deadline. The label is for your
records, not the recipient's name. Review the access summary before creating
and privately sharing the link. **Copy invitation link** confirms with
**Copied!**; **View invitations** returns to the pending list. The deadline
expires the unused link, not the accepted account. Invitations work once and
are consumed only after successful registration. Capability invitations do not
add Group memberships.

Use the [account and Group workflow](#account-and-group-workflow) for explicit
Group invitations. The issuer needs management permission for every selected
membership both at issuance and acceptance. See
[default account roles](default-user-groups.md) for enrollment and removal rules.
Recovery preserves the account and permissions and requires Operator access.

Choose **Add a service account** for shared automation. A Service account is an
account for an external program that signs in with an access token. Enter its
handle and display name, then select its Groups. Creation gives no token.
The account page separates **Account access**, **Tokens** and **Create token**.
People and Service accounts use the same Groups, Policies and Grants; the
account's creator supplies no lasting permissions.

Create a Service account with explicit Groups from the CLI:

```sh
hbr users add dualla --kind service --display-name Dualla --group default --group administrators
```

For an existing account, open its token link and choose **Account access**.
**Save account access** applies the complete active host Group selection in one
transaction, checking current management permission for every affected Group
and preserving unrelated members. Rejected saves change no memberships. If
permissions changed or the connection failed, reload the account to inspect its
current memberships before saving again. Independent Grants may still supply
access after a membership is removed. Membership never grants OS Operator
access.

Use **Full account access** to follow current account permissions, or choose
**Restricted access** for additive Repository and operation selections. See
[token controls and CLI examples](../authentication.md#personal-access-tokens).
Creating a token does not add permissions or Group membership. The per-account
token list supports inspection and revocation. Revocation requires current
credential-management permission and records an audit Event; historical issuance
is not permanent authorization. Disabling the account stops all its credentials
and preserves history. Browser token issuance and revocation require fresh
authentication.

Capability-token APIs retain their dependent Grants and fixed limits. An
administrator with current delegation permission can transfer a capability
Service account's manager in Settings. The recipient must be an active person
with current administrator and delegation permissions. Transfer preserves
Identity, history and existing issuer dependencies. Group-based token issuance
uses the Service account's own permissions instead of its manager's content
permissions.

Invitation and Service account forms have separate Settings URLs; browser Back
returns to Settings. Existing tokens do not widen when Group membership changes.

## Source ownership and targets

For Groups, Policies and Grants, `--repo` explicitly selects a **source owner**.
Omit it for host-owned records. It does not select a recipient or narrow a rule's
target. The server resolves Repository names to stable storage IDs.

```sh
hbr policies ls
hbr policies ls --repo platform
hbr policies add reader --operation git.read --target-repo product
hbr grants add read-product --policy <full-policy-id> --identity <full-user-id>
hbr grants ls --recipient-repo product
hbr grants show read-product
hbr grants explain read-product
hbr grants defaults show
hbr grants defaults set --policy repository_default
hbr grants defaults set --creator-policy repository_creator_default
```

Listing all received Grants requires `authority.read` on the recipient Repository and,
when supplied, the explicit source owner. It does not turn the recipient into
the source. Repository-owned Repository grants invoked by Operator retain the
source Repository's permission limits, including in offline tooling.
Standalone Policy and Grant `--config` accepts pinned references and inline
Grant Policies. Candidate Agent and Automation bindings require Repository
Configuration apply. The server validates inputs and stored references before
mutation; clients never open the installation database. Harbor checks Group
management, Grant issuance, credential validity and optimistic revisions
atomically before committing a change.

Use `hbr access explain <operation>` for current concrete access decisions and
`hbr access check <operation>` for an exit-status check. Both preserve
Repository target visibility, diagnostic permission and Run runtime
restrictions. The online `grants explain` summary omits internal proof IDs;
offline `admin grants explain` retains complete issuance inspection. Permission
defaults select only the Policy for future Repository grants, not existing
assignments.

## Browser administration

Open `/-/administration` while signed in to manage installation access.
The page requires current `users.manage` permission. Sensitive changes require
fresh authentication. Your own account settings are at `/-/account`.

## API contract

The authenticated namespace is `/api/v1/administration/`. The private Operator
socket serves the same routes. Browser mutations require the configured Origin;
CLI bearer credentials do not use browser cookies. Resource envelopes cannot select Operator, issuer, caller or credential limits,
or reassign stored source/file ownership. The owner query explicitly selects
the source namespace.

| Route | Method | Request / response |
| --- | --- | --- |
| `users` | GET | Existing account JSON array, including disabled records |
| `users-create` | POST | `handle`, `displayName`, `kind` (`person` or `service`), and explicit `groups`; returns account JSON with 201 |
| `account-groups` | POST | `user`, required `groups` array (empty clears active host memberships), and `revision` from token options; applies atomically and returns the new revision |
| `tokens` | GET / POST | `user` query lists tokens; issuance takes `user`, `name`, `mode` (`full` or `restricted`), `hours`, additive `selections` and `installation` operations |
| `tokens/revoke` | POST | `{ "id": "full-token-UUID" }`; current credential-management checks and audit |
| `tokens/extend` | POST | `{ "id": "full-token-UUID", "hours": 720 }`; extends the same unrevoked token from now, preserving its access limits |
| `token-options` | GET | `user` query; account, Repository and operation choices; authorized Group managers also receive Groups and the selection revision |
| `account-events` | GET | `user` query; private account audit, available to the account or authorized credential manager |
| `users` | POST | `{ "user": "handle-or-id" }`; disables account |
| `invitations` | POST | `{ "groups": ["name-or-full-id"] }` |
| `recovery` | POST | `{ "user": "handle-or-id" }`; Operator only |
| `groups`, `policies`, `grants` | GET | Domain record arrays, sorted by name |
| `groups`, `policies`, `grants` | PUT / DELETE | Envelope with `Group`, `Policy`, or `Grant` domain record |
| `defaults` | GET / PUT | CreationDefaults record with `RepositoryPolicy` and `CreatorPolicy` |

Invitation/recovery responses contain `id`, `secret`, `origin`, `expiresAt` with
status 201. The secret belongs in `origin/auth#invitation=<secret>` and must be
handled as a credential. Resource mutations return `{ "ok": true }`; defaults
PUT returns the selected record. Invalid input is 400, authentication is 401,
permission or protected-mutation rejection is 403, missing resources are 404,
and stale revisions/ownership conflicts are 409.

Collection queries accept `owner=<repository>`; Groups also accept
`group=<name-or-id>` for exact-Group authorization. Grants accept
`recipient=<repository>` for received assignments and `explain=<full-grant-id>`
for an issuance summary (`grant`, `revision`, `issuancePaths`, `boundary`). Grant
arrays redact internal `Evidence`. PUT envelopes optionally include `Options`
for CLI flag references, `Declaration` for a standalone FileGrant, and `Policy`
for its atomic inline definition; `Revoke: true` retires a Grant without removal.
Harbor selects or recomputes source, ownership, provenance, trust epoch, issuer
and issuance evidence from stored state. Updates must carry the current resource
`Revision`. A failure rolls back the Policy and Grant together.

## Offline maintenance

Direct database tools live under `admin`: `admin users` registers or migrates
Identity metadata, `admin groups`, `admin policies` and `admin grants` repair
permissions, and `admin authority` inspects or resets defaults and runs local
diagnostics. They require `--repo-path` or `--db-path` and OS access to the
store. They are unavailable inside a Run. Use them for offline repair, not
signup, login or ordinary remote administration. Server startup and database
backup and migration remain host maintenance operations.

## Browser notifications

Web Push is host-level server configuration. It requires a VAPID keypair for the
Harbor origin and an encrypted host Secret containing the private key. Generate
the keypair and store the private key in the host Secret store:

```bash
hbr secrets generate-vapid
```

The command prints the public key and the matching `serve` flags. Start or
restart the server with those values:

```bash
hbr serve \
  --repo-path /srv/hbr/repos \
  --listen-addr :8080 \
  --public-origin https://hbr.example.com \
  --web-push-vapid-public-key '<vapid-public-key>' \
  --web-push-vapid-private-key-secret web-push-vapid-private-key
```

Each browser reconciliation records its public HTTPS origin and uses that as
the VAPID subscriber. When TLS terminates at an upstream reverse proxy, pass
`--public-origin https://<public-host>`; Harbor does not trust client-supplied
forwarding headers for persisted subscription identity. A server that terminates
TLS directly derives the origin from the TLS connection and request host.
`--web-push-subscriber` overrides the subscriber globally, for example
`mailto:admin@example.com`.

After restart, `GET /_hbr/push/config` returns `{"enabled":true,...}`. Browsers
require a secure origin for the Push API; localhost works for local development,
and production requires HTTPS. On iOS, install Harbor to the home screen from
Safari before enabling notifications. To verify notifications:

1. Open Harbor, use the footer button to enable notifications, and allow the
   browser permission prompt.
2. Close all Harbor tabs.
3. From another Actor, append a Post Message that directly mentions `@local`.
4. Confirm that the notification arrives and clicking it opens the target Post.
5. Reopen Harbor, disable notifications from the footer, and confirm that the
   server subscription is removed.

## Internal error reporting

Internal error reporting is host-level server configuration. It is disabled by
default. Enable it by naming the Repository that receives operational error
Posts when starting the server:

```bash
hbr serve \
  --repo-path /srv/hbr/repos \
  --listen-addr :8080 \
  --error-reporting-repo hbr.git
```

When enabled, eligible server-side 500 paths create a best-effort Post of
Kind `error` in the configured Repository. The system Actor
`internal-error-reporter` authors the Post and includes the incident ID,
fingerprint, operation, request route, Repository or storage ID when available,
error class, redacted cause, redacted resource and context payloads, and a
reporter stack.

Error reporting does not replace the original error response. If Harbor cannot
write the Post, if reporting is disabled, if recursion protection fires, or if
the same fingerprint was reported recently, the server writes a structured
`internal error report fallback` log entry with the incident ID and fingerprint.
Duplicate fingerprints are suppressed for five minutes by default.

To smoke-test a configured server, request the private system endpoint:

```bash
curl -i http://127.0.0.1:8080/_hbr/boom
```

The endpoint returns `500 Internal Server Error`. A configured server creates
an `error` Post titled `Internal error: system.boom` in the error-reporting
Repository, or emits the fallback log if Posts cannot be written. Repeated
requests within the five-minute window reuse the same fingerprint instead of
creating another Post.

Error Posts are triage records only. Harbor does not create implementation
branches from them; Operators or Repository Automations decide how to assign,
link or escalate each report.
