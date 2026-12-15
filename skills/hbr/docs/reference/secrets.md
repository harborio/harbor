# Secrets

A Secret is a named value that Harbor stores encrypted and supplies to a Run,
Service, webhook, or Sync target. Configuration refers to a Secret by name and
never contains its value.

## Identity and ownership

A Secret has a stable UUID, name, kind, owner, positive integer revision,
creation time, and update time. Public metadata includes `id`, `displayId`,
`name`, `kind`, `revision`, `createdAt`, `updatedAt`, and `repositoryId` for a
Repository-owned Secret. Names are unique within one owner. Host Secrets belong
to the installation; Repository Secrets belong to one Repository's stable
storage ID.

Consumer references are a bare Repository name, `repo:<name>`, or explicit
`host:<name>`. Bare references require a consuming Repository and never fall
back to host ownership. Owner-qualified ID references also resolve within that
owner, such as `repo:secret-12345678`. Neither full IDs nor prefixes bypass
ownership. A host Secret and any number of Repository Secrets may share a name.
Bare names always mean the consuming Repository, and host selection requires
`host:`, even for IDs.

## CLI and API

`hbr secrets add <name> [--repo <repository>]` creates or atomically replaces a
Secret. Use the same command to rotate its value. Choose a [kind](#kinds) with
`--kind` (default: `github-token`). Use `--value-stdin` to read exact bytes
from stdin, including trailing newlines, or set `HBR_SECRET_VALUE`. `--value`
is also accepted, though command arguments can be visible in process lists or
shell history. The value limit is 1 MiB. Creation prints the usable name;
deletion is silent.

`hbr secrets ls` and `hbr secrets show <name-or-id>` return metadata only and
support `--json`. `hbr secrets rm <name-or-id>` removes the selected Secret.
Pass `--repo` for Repository Secrets; omitting `--repo` manages host Secrets.
Runtime supports Repository Secret management through its Repository transport,
subject to its frozen capabilities and current permissions.

Host endpoints require installation-scoped `secret.host.control`:

```text
POST   /api/v1/secrets
GET    /api/v1/secrets
GET    /api/v1/secrets/<name-or-id>
DELETE /api/v1/secrets/<name-or-id>
```

Repository endpoints use the Repository resource transport:

```text
POST   /<repository>/secrets
GET    /<repository>/secrets.json
GET    /<repository>/secrets/<name-or-id>.json
DELETE /<repository>/secrets/<name-or-id>
```

`POST` accepts `{"name":"token","kind":"opaque","value":"..."}` and returns
metadata with status `201`. Collection responses contain a `secrets` array.
There is no value-read endpoint. Foreign and absent IDs return the same
not-found response within an authorized ownership scope. Callers without
management permission receive a generic permission denial without foreign
metadata.

## Kinds

Use `--kind ssh-private-key` for an Environment SSH-agent key. Creation and
rotation validate its format, algorithm, and size before saving. Invalid input
returns an error and leaves any existing value and revision unchanged. See
[SSH-agent keys](../operate/environment-ssh-agent.md#keys-and-host-verification)
for supported formats and limits.

`opaque` labels arbitrary credential bytes. `github-token`, the CLI default,
labels a GitHub token. Neither validates the credential's format or checks it
with an external service. Other nonempty labels are accepted as metadata
without format validation. A kind grants no permission and does not restrict
which consumer can select the Secret; consumers validate values at use.

## Permissions and consumption

`secret.host.control` manages host Secret metadata and values, including
`hbr secrets generate-vapid`. Users and Agents with this permission use the
same authenticated API. New installations include it in `administrators`.
`repository.*` excludes it. The Operator socket remains available for recovery.

`secret.control` is a Repository-scoped operation for managing Secret metadata
and values; it does not grant host administration. Standard Repository
maintainer Policies include it; reader and contributor Policies do not.
`secret.use` governs a selected consumer reference and is distinct from
management. Exact selectors treat bare names and `repo:` as equivalent, while
`host:` is a distinct ownership scope. A Repository-only Grant never authorizes
a same-name host Secret, and a host-only Grant never authorizes a Repository
Secret. Credential limits enforce the same distinction. In use Policies,
`secret.repository.id` identifies the consuming Repository's permission scope;
lookup separately enforces Secret ownership. Declaring ownership or a
reference does not distribute execution permission automatically.

Binding a host Secret in a Sync target, Automation, or Environment Service
requires `secret.use` for that selection and the resource's configuration
permission. Execution independently checks the acting Identity's current
`secret.use` permission. Administrators hold host Secret use separately from
`repository.*`.

Human requests use current account Grants and saved credential limits. Runtime
requests also require their frozen Repository mutation capability and current
execution binding. Account administrator labels grant no bypass. Startup
preserves customized Policies, suppressed Repository defaults, revoked Grants,
and bounded credentials. When an operation is denied, ask a Repository
maintainer to check the relevant `secret.control` or `secret.use` scope and
credential limits. Host management requires `secret.host.control`; refusals
print `hbr grants request` to open a Grant request. Candidate preview reports
missing references as `invalid_reference`; Approval cannot create a missing
Secret.

Harbor resolves Secret values across webhook signing, Run injection,
Environment Services, Image build injection, and Sync target authentication.
Each use checks current permissions for the consuming Repository. Built-in sync
and Image publication use narrowly selected current Repository grants rather
than borrowing an administrator's permissions. A manually queued sync keeps its
initiating caller's limits; retries do not gain broader credentials.

Harbor resolves values when execution needs them. Every webhook or sync attempt
resolves the current value. Restarting an Environment Service compares its
retained injected environment with the newly authorized value and replaces the
stopped workload when they differ, keeping Service identity and retained
volumes. Running Services keep their injected value even after the Secret is
deleted; Harbor never mutates a running process environment.

Webhook signing keeps keys inside the server. Process injection, including
Image build and Agent injection, exposes values to the consuming process. Log
redaction does not prevent a process from reading its own environment. Harbor
retains one active signing key per Secret; webhook receivers must coordinate
key overlap. Secret ownership does not change webhook destination Policies.

## Storage, revisions and audit

The host database stores all encrypted Secret values and encryption keys.
Repository databases do not store Secret values or keys.

Rotation updates ciphertext and revision atomically. Value resolution reads
ciphertext and revision together under current permissions, so a concurrent
revocation takes effect cleanly. Harbor retains only the active encrypted
value. Revisions contain no credential material.

The host audit log records lifecycle changes and value resolution attempts,
including principal, owning and consuming Repository, operation, reference,
Secret ID, resolved revision, consumer, Run ID, delivery ID, attempt, outcome,
and timestamp where available. Lifecycle changes and their audit records commit
together. Denied pre-resolution attempts omit Secret metadata. Service consumer
labels include the Environment and Service IDs. Webhook attempt history also
records the resolved Secret ID and revision. Audit records contain no Secret
values, request bodies, decrypted ciphertext, or protected Grant details. An
audit storage failure blocks resolution or lifecycle mutation.
