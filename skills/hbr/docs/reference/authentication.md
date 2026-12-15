# Authentication and access

Authentication identifies the account making a request. Permissions decide
what that account can do. This reference defines sign-in, credential limits
and access boundaries for a Harbor installation.

Use [Signing in](../authentication.md) for browser, CLI and Git procedures,
[installation setup](../operate/local-installation.md) for server paths and
connection selection, and [server
administration](../operate/server-administration.md) for account and Group
management. A Group is a named set of Identities that can receive a Grant. A
Grant assigns a Policy to an Identity, Group or Repository. A Policy is a
named set of permissions. An Identity is who acts: a User, Service account or
Agent.

## Installation contract

The authentication origin is a canonical HTTPS origin, without a path, query,
credentials or fragment. Its hostname is the WebAuthn relying-party ID.
`--public-origin`, when supplied, must match `--authentication-origin`. Keep
the origin and persistent host database stable across restarts; changing the
origin can make enrolled passkeys unusable.

The plaintext exception is an exact `http://localhost` origin with a loopback
listener. Loopback IP addresses and localhost subdomains do not qualify. `hbr
serve` defaults to `http://localhost:8080`. Authentication applies to local
and remote installations; ordinary HTTP never supplies trusted OS access.
Authenticated Git uses smart HTTP; authenticated serving rejects SSH Git
configuration.

HTTPS cookies are host-only, Secure, HttpOnly and SameSite=Strict:

| Cookie | Purpose | Lifetime |
|---|---|---|
| `__Host-hbr_ceremony` | Bind a passkey challenge to its browser | At most five minutes |
| `__Host-hbr_session` | Authenticate a browser session | 12 hours |
| `__Host-hbr_admission` | Bound anonymous authentication attempts | 15 minutes |

The HTTP localhost exception uses `hbr_ceremony`, `hbr_session` and
`hbr_admission`, without Secure or the `__Host-` prefix. Other cookie
protections and same-origin requirements still apply. The CLI retains the
localhost admission cookie for its approval flow.

The private Operator socket is a separate Unix transport. The Operator has
shell access to the server host and does not sign in. The socket has mode 0600
in a private directory owned by the server OS user. Linux peer authentication
requires the connecting UID to equal the server's effective UID. Unsupported
platforms refuse socket startup. Never forward this socket or mount it into an
Agent Environment. No HTTP header, account permission or Actor ID supplies
Operator access.

## Human accounts and one-time CLI grants

`hbr users create` (also `users add`) requires installation-wide
`users.manage` and permission to manage each explicitly selected Group. There
is no implicit membership. Creation returns a User ID and creates the account
and selected memberships together, without a passkey. Invalid or unavailable
Groups leave no partial account.

The default kind is `person`. Add `--kind service` to create a Service account.
Service accounts can omit Groups to start without permissions. Creating the account
does not create a token; see [account tokens](../authentication.md#personal-access-tokens).

For an administrator already signed into the intended installation, this
creates a human account in the existing `default` Group and prints its login
grant:

```sh
hbr users create alice --display-name 'Alice Chen' --group default
hbr users login-token alice
```

`users login-token` accepts an exact handle or unambiguous User ID. It
requires an enabled human account and installation-scoped `users.login.issue`,
independently of `users.manage`. `repository.*` excludes this permission.
Limited credentials, Runs and callers inside Environments cannot issue these
grants. Use an unrestricted signed-in administrator or the private Operator
socket.

A login grant is a random 256-bit secret, printed once, valid for 15 minutes.
JSON output contains `secret` and `expiresAt`; only its hash is retained.
Share it privately. One unused grant per User exists; replacement invalidates
the previous grant. It cannot authenticate API or Git requests directly.

`POST /auth/cli/redeem` accepts JSON `token` and `name`. Successful redemption
consumes the grant once and issues a normal 30-day live CLI session for the
same installation-qualified Identity. Expired, disabled-account,
foreign-installation and replayed grants fail without issuing a credential.
Failed issuance leaves the grant unconsumed.

The CLI's `--one-time-token` reads hidden terminal input;
`--one-time-token-stdin` reads stdin explicitly. These flags conflict with
each other, `--token-stdin` and `--no-browser`. The exchange rejects redirects
and requires HTTPS or the exact localhost exception. Use the [CLI grant
procedure](../authentication.md#cli-access-without-a-passkey) for redemption.

Issuance and redemption change no permissions, memberships, passkeys or other
sessions. A grant supplies full current account access, without additional
saved limits. It creates no browser session or passkey. Replacing a grant does
not revoke a lost CLI credential; revoke that credential separately. Recovery
invalidates outstanding login grants.

## Account and invitation lifecycle

Passkey registration and sign-in require discoverable credentials, user
presence and user verification. Harbor verifies the signature, challenge,
relying-party ID and configured origin. Private keys remain with
authenticators.

Challenges expire within five minutes, bind to the ceremony cookie and work
once, including failed verification. Adding a passkey also requires the
original session and authentication within five minutes. Login rotates the
browser's previous session; an authenticator clone warning rejects sign-in.

Visiting `/auth` supplies a signed admission ticket. Reload preserves an
unexpired ticket; restarting Harbor invalidates tickets. Reload `/auth` to
replace one. Tickets grant no Identity or permissions. Forwarded address
headers do not determine authentication rate limits.

Anonymous ceremonies, authenticated account actions and CLI approval have
separate bounded rate pools. Each client or account pool allows 30 attempts,
replenished by one every two seconds. Each pool has a separate 300-attempt
global backstop, replenished by ten per second, and at most 1,024
idle-expiring records. Rejected client requests do not consume global credits;
invalid tickets allocate no records. At most 1,000 challenges remain
outstanding. Ticket rotation remains subject to global limits; these controls
do not prevent distributed denial of service. Anonymous pressure does not
consume signed-in security-action allowance.

Cookie-authenticated mutations and passkey ceremony POSTs require the exact
configured Origin. Account actions accept browser sessions, not bearer tokens
masquerading as sessions. Sensitive actions require authentication within five
minutes. Authentication and account JSON responses are not cached. Enrollment
and account pages forbid framing and third-party scripts.

Account security lists named passkeys and credentials. Removing a passkey
retains at least one and revokes all browser sessions. Passkeys have no
scheduled expiry. Browser logout leaves API and CLI credentials intact.
Disabling an account stops its sessions and tokens while preserving Identity,
history and permissions.

Invitations work once and create no account on GET. Setup invitations expire
after 15 minutes and enroll a fresh human Identity in the shared `default` and
`administrators` Groups. They never inherit or rename Local User. Invitation
and recovery links carry the secret only in a URL fragment. The enrollment
page clears it and submits it in a header at registration, never in the HTTP
request URL. Share these links privately; keep them out of Posts, logs,
screenshots and Repository files. Other enrollment rules belong to [default
enrollment and membership](../operate/default-user-groups.md).

Capability invitations offer bounded access to selected Repositories, which
hold Git code and project resources. Issuance checks current delegation
rights; acceptance checks them again. Failed acceptance, replay or changed
issuer rights cannot leave a partial account, passkey, session or Grant.
Capability invitations never join global default Groups, even with
all-Repository scope. Explicit Group invitations require management rights for
every membership at issuance and acceptance.

Recovery requires the private Operator socket and an enabled existing account.
The returned secret works once, expires after 15 minutes and requires
replacement passkey registration. Successful recovery replaces passkeys and
revokes the account's sessions, service tokens, outstanding recovery/login
grants and credentials it issued. Identity and permissions remain unchanged.
Handle or email knowledge does not authorize recovery. Use the [account
recovery
procedure](../operate/server-administration.md#account-and-group-workflow).

## CLI and access credentials

Browser-approved CLI login uses separate approval and polling secrets with a
five-minute deadline. The terminal proves possession of its private verifier
against a SHA-256 challenge. It first obtains an admission cookie in a private
in-memory jar, without receiving a browser session. Start and poll share a
separate bounded CLI pool. A browser Origin, when present, must match the
configured origin.

The approval URL carries its secret in a fragment. A freshly authenticated
browser session explicitly approves it through `/-/account`. Polling requires
the terminal secret and verifier; approval can issue only one credential.
Unapproved, expired, invalid and replayed claims cannot issue credentials.
Only hashes of opaque invitation, recovery, session and token secrets are
retained.

CLI login creates a 30-day session following current account Grants and Group
membership. `GET /api/v1/me` reports the authenticated Identity; `POST
/api/v1/auth/logout` revokes the presented credential.

Personal tokens act as their owning User. Service tokens act as an existing
managed Service account, an account for an external program using an access
token. Issuing another token does not create another account. The current
`POST /-/administration` action `create-service-token` creates the Service account,
first token and dependent Grant together. It accepts `handle`, `displayName`,
token `name`, Repository scope, capabilities and expiry. Action
`service-token` requires the existing account's `subject` ID. These actions
require the current manager's permissions; failed creation leaves neither
account nor credential.

Service credentials retain issuer and Grant dependencies. Explicit management
transfer preserves the Service account Identity and history. The recipient must be an
active person with current administration/delegation rights. Transfer does not
reparent or widen existing Grants. See the [service administration
procedure](../operate/server-administration.md#browser-invitations-and-service-accounts).

### Access summaries and Repository selection

The account summary names only visible Repositories. Its capability presets
summarize whole-Repository coverage; narrower object or ref rules still apply.
Administration navigation requires the same live `users.manage` permission as
its endpoint. Account administrator metadata supplies no permission.

Bounded token issuance records Repository selections, capabilities and expiry.
Each request intersects those limits with current account permissions.
Issuance requires current access covering the selection; invitations and
service tokens also require matching delegation rights. Broader later Grants
never widen stored limits. Management, credential issuance, force push and
deletion are excluded from the bounded content editor.

`repositories` accepts at most 128 visible names or storage IDs; the single
`repository` field is also supported. Selected names resolve to fixed storage
IDs. Selecting every listed Repository remains fixed. The separate `scope:
"all"` selector includes future Repositories and requires wildcard access and,
where applicable, delegation. Invitation acceptance validates the complete
selection together. New Repositories cannot enlarge a fixed selection.

Tokens require HTTPS or exact HTTP localhost. CLI credential files have mode
0600. Credentials are not forwarded to other origins or through redirects. Git
accepts a token as a Basic-auth password with any nonempty username. Never put
secrets in URLs, arguments, Posts or traces. See [Git credential
matching](git-credentials.md) for helper rules.

### Explicit Run viewing access

A Run is one execution of an Automation. The `runs` preset adds `run.list`,
`run.read` and `run.logs` to content reads. It grants no execution control,
Automation management, Environment operation or Operator access. `run-control`
adds `run.read`, `run.retry` and `run.cancel`, without list/log permissions
beyond its included content reads. See [Run
control](../operate/run-control.md).

### Explicit Automation viewing access

An Automation is configured work, optionally started by matching Events.
`automation-list` and `automation-read` add `automation.list` and
`automation.read`, respectively, to content reads. Neither grants execution or
configuration management. The [Automation field
contract](automations.md#authenticated-viewing) defines summary and redacted
detail disclosure. Full Automation configuration requires `automations.manage`
on that Automation in addition to `automation.read`.

The `authentication_access` Policy and issuer's delegation bounds must permit
operations offered by an invitation or service token. Existing Policies and
credential limits remain unchanged on startup. Policy edits alone do not
expand Grant narrowings or credential limits.

## Command capabilities and denied requests

Signing in establishes Identity. Each operation also needs a supported
transport, current account permission and any credential limit covering its
target. Browser and live CLI sessions follow current rights immediately;
signing in again does not repair missing Grants. Replace a bounded token when
its limits exclude an operation the account already holds.

A refusal naming no public permission mapping means the route is unsupported.
An Operator-only operation requires the private socket or explicit offline
maintenance. Neither broader account rights nor reauthentication changes that
transport boundary. Hidden and nonexistent resources retain indistinguishable
errors. CLI errors suppress arbitrary HTML/plain text and bound structured
text; a redacted configuration view does not promise a missing-permission
explanation.

Ordinary authenticated access includes these independently authorized
families:

- Repository content, Git, Posts and Artifacts, including filtered collections
  and separately authorized mutations. A Post records discussion or work. An Artifact
  is a file linked to a Run or Post.
- Run list, detail, logs, Artifacts and retry/cancel. Control also requires
  `run.read`; Artifact access requires independent `artifact.read`.
- Environment read, lifecycle, entry, exposure and CLI-managed configuration.
  An Environment is one running, writable place where work happens. Account SSH
  keys require personal browser or live CLI sessions; scoped tokens and Runtime
  cannot manage them. See [Environment rights and exclusions](../operate/authenticated-environments.md).
- Agent, Image, Sync target, conversation and retention inspection/control through
  their independent resource permissions. Configuration stays redacted without
  installation-scoped `config.read`. See [Repository roles](../operate/repository-roles.md)
  for the operation sets and [access workflows](../operate/repository-access-workflows.md)
  for commands.
- Automation viewing, configuration, concurrency and execution through separate
  permissions. Snapshot execution requires an approved execution binding;
  [Automation configuration](automation-configuration.md) owns that contract.
- Account, Group, Policy and Grant administration through independently checked
  permissions. [Server administration](../operate/server-administration.md)
  defines ordinary administration versus Operator and offline boundaries.
- Installation diagnostics with `diagnostics.read`, and host Secret operations
  with their installation permissions. Repository permission alone supplies
  neither. See [Secret access](../secrets.md).
- Self permission explanations for independently readable targets. Richer and
  other-Identity diagnostics remain separately restricted. See
  [Permission explanations](authority-explain.md).

## Ordinary route inventory and fail-closed boundary

Anonymous access covers minimal `GET`/`HEAD` health at `/health`, `/up` and
`/api/v1/status`, `/auth`, sign-in ceremonies, CLI start/poll/redemption and
embedded fingerprinted assets beneath `/_hbr/assets/`. Authentication entry
points still enforce their Origin, secret, challenge and rate requirements.
Anonymous status discloses no provider, configuration or Environment
inventory. Authenticated installation diagnostic reads have their own
permission checks.

`/-/account` requires a browser session. `/-/administration` additionally requires
current `users.manage`; sensitive mutations require fresh authentication.
`/api/v1/administration/` exposes the separately authorized administration
API. Unknown routes remain denied until explicitly supported. An administrator
cannot enable an unclassified operation.

Repository collections filter by current `git.read`, including each listed
Repository's own branch freshness. Hidden names, IDs and aggregate freshness
are excluded. Repository HTML additionally requires collection `post.read`
because it renders Branch posts. Object-only reads do not authorize
collections. Client-supplied authors cannot replace the authenticated Actor,
an Identity acting within a Scope. A Scope is the piece of work an Identity
acts on. Actor IDs remain stable across handle changes.

Run collections require `run.list`; explicit Repository filters must be
allowed. Unfiltered results contain only permitted Repositories. Detail
requires `run.read`; logs and live logs require `run.logs`. These viewing
permissions select whole Repositories, including future Runs, rather than
exact Run IDs. List-only summaries omit `payload`, `result`, `artifacts` and other
detail fields. Artifact metadata and Run Artifact content aliases require
independent `artifact.read` for the associated Artifact. A known alias
supplies no rights. Denied logs remain explicit without hiding permitted
details or starting streams.

### Live updates and notifications

Post collection/detail streams and overview invalidations require
Repository-wide Git, Post and Artifact reads. Object-only Grants cannot
subscribe to an unfiltered stream. Cookie sessions work with native
EventSource; other clients can use Bearer or Basic authentication.
Query-string credentials are unsupported.

Run fragments require `run.list`. Readers without it still receive
conversation updates and a refresh showing the current access explanation.
Overview streams supply no Environment fragments or additional Run detail
rights.

Every streamed payload and idle heartbeat repeats credential and current
permissions checks. Access changes cannot race disclosure. A two-second
write/flush deadline ends stalled streams without indefinitely blocking
permission changes. Access loss sends terminal `access-denied`; the UI stops
reconnecting until reload. Transport failures show disconnection.
Resynchronization repeats read requests, preserves local edits and never
replays successful mutations. A sign-in redirect does not count as successful
resynchronization.

Authenticated push configuration, service-worker and manifest reads expose
public configuration/static resources. Personal browser and live CLI sessions
can register or delete account-owned subscriptions. Scoped tokens, Service accounts,
Runtime and Operator callers cannot manage them. Browser mutations require the
canonical Origin. A client-supplied account or device ID cannot select
ownership. Only the owner can refresh/delete an endpoint; conflicting
registration returns 409 and requires a fresh browser subscription.

Delivery targets the mentioned host User's default Actor, excludes
self-mentions and checks enabled-account, Repository Git and concrete Post
read rights before sending. Logout does not unsubscribe a device; disable
notifications before leaving a shared device. Previously accepted provider
notifications cannot be recalled. Unowned subscriptions are never
adopted or delivered in account mode. Host User mentions require an Identity
already known to the Repository.

### Git callbacks and Runtime

Git smart HTTP checks current ref rights and token limits for reads and
writes. Browser cookies cannot authorize Git push. Receive-hook callbacks use
a separate short-lived credential bound to the Actor and push request.
Ordinary tokens and anonymous callers cannot authenticate callbacks. Callbacks
use the configured private HTTP listener, never a caller's Host header or
public TLS proxy. Wildcard listener addresses resolve to loopback for this
callback.

Runtime is the restricted access channel inside a Run or Environment. Ordinary
credentials cannot create Runtime context or select Operator access. Runtime
retains its Actor, placement and captured/current permission limits, using
public permission checks. Agent Git transport remains separate from ordinary
service-token access. See [Runtime access](run-runtime.md).

## Installation default administration

`authority.defaults.manage` permits installation-wide default repairs. The
`administrators` Group receives it on new installations. Existing Policies and
credential limits remain unchanged when Harbor starts or upgrades.

The permission covers these authenticated administration operations:

- `POST /api/v1/administration/reset-defaults` restores built-in Policy definitions.
- `POST /api/v1/administration/enable-repository-creation` grants creation to the pinned default Group.
- `GET` and `POST /api/v1/administration/enrollment-group` inspect or select future enrollment. POST accepts `Group`, a Group ID or an empty string.
- `POST /api/v1/administration/enroll-defaults` enrolls an existing User. It accepts `User` and optional `Administrator`.
- `POST /api/v1/administration/migrate-group` previews or applies a reviewed manifest. It accepts `Plan`, `Phase`, `Apply` and `SignedInVerified`.

The corresponding commands are `hbr admin authority reset-defaults`, `hbr
admin authority enable-repository-creation`, `hbr admin users
enrollment-group`, `hbr admin users enroll-defaults`, and `hbr admin users
migrate-group`. Without database flags, each uses the selected signed-in
installation. Explicit `--repo-path` or `--db-path` selects offline
maintenance, which needs server files and remains unavailable through Runtime.

This permission can restore broad administrator access. Ordinary
`groups.manage` and `grants.manage` do not include it. A Repository cannot
authorize these repairs through its own Configuration. `repository.*` excludes
this installation permission. Account recovery and first-User setup keep their
separate Operator paths.

## Resetting installed default Policies

With installation-scoped `authority.defaults.manage`, run:

```sh
hbr admin authority reset-defaults
```

This explicitly overwrites built-in Policy rules and includes with the running
binary's definitions. Inspect and back up Policies first. There is no
confirmation prompt; success is silent. The private socket is optional.
`--repo` is rejected; explicit database flags select offline maintenance.
Startup alone preserves edits.

Reset selects these definitions:

- Seven shared Policies by stable ID: `repository_self`, `resource_read`,
  `ordinary_write`, `repository_default`, `repository_creator_default`,
  `group_default` and `admin_group_default`. Canonical names are restored;
  absent definitions are created.
- Host-owned CLI Policy `authentication_access` by name and ownership.
- Host-owned CLI Policies named `account-administrator-<account ID>` for existing
  accounts, including disabled accounts. Reset preserves these definitions for
  history without reviving retired private administrator Grants.

Renamed authentication Policies and unrelated custom Policies are outside this
selection. Custom rules and includes in selected definitions are overwritten.
Policy IDs, ownership and references stay stable. Reset does not create
missing account-administrator Policies, enroll accounts or issue credentials.

Removed Policies remain tombstones. An unavailable host source, name conflict,
missing/removed included Policy or issuance-bound failure aborts the entire
reset. Resolve the reported issue before retrying; no partial reset is
committed. Permission validation and audit Events still apply.

Reset preserves Groups, membership, Grants, recipients, revocations,
Repository default enablement/suppression and the Policy selected by `hbr
grants defaults set`. It never widens Grant `Narrowing`, dependent issuance
proofs, management bounds or credential limits. An existing Grant can remain
narrower than its reset Policy. An administrator's invitation-management
bounds also remain unchanged.

An expansion exceeding a dependent Grant's original issuance evidence can fail
validation rather than silently rewrite that evidence. Broader intended access
requires separate authorized Grant or credential administration. See
[installed access definitions](#installed-access-definitions) for update
scope.

## Repository creation

`repository.create` authorizes allocation in this installation's Repository
namespace. It grants no Operator access, account administration, default
changes or Runtime allocation. Browser and live CLI sessions evaluate current
Grants and memberships. Creation is offered only when the caller holds this
permission; JSON and native form submission check the same rights.

Creation gives the Repository its selected default Policy and the signed-in
creator a Grant restricted to that Repository. The initial creator Policy
allows every operation there. `noDefaultGrant: true`, or `hbr repo add
--no-default-grant`, disables the Repository contribution. Operator creation
issues no creator Grant. See [creation
defaults](authority-declarations.md#defaults-and-administration).

Conflicting names return 409. Failed initialization removes the new registry
entry and files. Configuration failure after durable permission defaults
retains the Repository and reports its configuration status for repair.

All-Repository tokens do not acquire installation creation permission. A
freshly authenticated browser can POST this complete JSON body to `/-/account`,
using its session cookie and matching Origin, to issue a one-hour
creation-only token:

```json
{"action":"personal-token","scope":"installation","capabilities":["repository-create"],"name":"creation only"}
```

`hours` defaults to 1; accepted values are 1 to 2160. This scope accepts no
Repository selections. Issuance and use check current creation rights. The
token grants no Repository read, clone, push, delegation or host
administration rights. Use `--skip-clone` for provisioning; use a live CLI
session for create-and-clone. Existing credentials remain unchanged.

This complete declaration defines installation creation permission:

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  policy provision_repositories {
    actions = ["repository.create"]
    allow on installation {}
  }
}
```

The Policy alone grants nothing; assign it to an authorized recipient.
Predicates and Repository selectors are invalid for `repository.create`.

To enable creation for an established pinned default Group, an authorized
installation administrator runs:

```sh
hbr admin authority enable-repository-creation
```

This adds an independent narrow Policy/Grant. It does not enroll accounts,
substitute a same-named Group, reset Policies, change creation defaults or
widen credential limits. Repeated execution creates no duplicates and does not
reactivate removed records. Missing or retired Groups require explicit repair.
The operation requires `authority.defaults.manage` and is unavailable in
Runtime.

## Installed access definitions

Startup preserves installed Policies, Grants and credential limits. Fresh
shared defaults include Run viewing, administrator Run control/Automation
viewing, `secret.use` and `retention.execute`. Existing installations receive
broader rights only through explicit authorized administration.

Default-Policy reset replaces selected built-in definitions. Repository role
Policies and supplemental administrator Policies require separate reviewed
updates. Inspect the Group's actual Grants before changing definitions;
updating an unused Policy supplies no access. Preserve unrelated rules and
restrictions.

Policy changes never widen existing Grant narrowings, dependent issuance
bounds or restricted credential limits. Review Grant changes separately and
replace bounded credentials when their saved limits exclude intended
operations. Use [Repository role upgrades](../operate/repository-roles.md) for
the supported procedure, rather than treating restart or sign-in as an access
repair.
