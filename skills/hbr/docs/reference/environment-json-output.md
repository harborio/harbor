# Environment command JSON output

Use `--json` on structured `hbr env` commands to receive machine-readable output
for Environments (running, writable workspaces started from an Environment
configuration).

```sh
hbr env show env-12345678 --json
hbr env services env-12345678 --json
hbr env exec env-12345678 --background --json -- sleep 60
```

Inside an authenticated Environment, `hbr env show --json` selects the current
Environment. `--json` does not change command placement, frozen permissions,
target validation, or Run provenance. Runtime commands use the injected socket
and never fall back to configured public credentials. Check `hbr help --json`
for command availability; `--json` support does not grant permission to run a
command.

Successful commands write one JSON object and a trailing newline to stdout, with
no table, color, or prose. Output uses camelCase API field names and full stored
IDs alongside `displayId` where provided. Allow additional fields when parsing.
Optional fields keep their API omission behavior, so an absent field does not
prove empty underlying state.

Errors exit with a nonzero status, print diagnostics to stderr, and write no
usage text or JSON envelope to stdout. An operation result can still report a
failed resource state without causing an HTTP or CLI error.

## Collections

Collection commands return an object with one named array. Harbor normalizes an
empty, null, or missing server collection to `[]`, never `null`.

| Command | JSON envelope | Notes |
| --- | --- | --- |
| `hbr env list` | `{"environments": [Environment, ...]}` | Inventory filters apply the same as in human mode. |
| `hbr env config list` | `{"environments": [EnvironmentConfiguration, ...]}` | Lists Environment configurations. |
| `hbr env services` | `{"services": [Service, ...]}` | Lists Services for one Environment. |
| `hbr env ps` | `{"processes": [Process, ...]}` | An empty list returns `{"processes":[]}` instead of the human-mode `"no managed processes"` error. |
| `hbr env endpoints` | `{"endpoints": [Endpoint, ...]}` | Lists Endpoints for one Environment. |
| `hbr env providers` | `{"providers": [Provider, ...]}` | Lists exposure providers on the server. |
| `hbr env ssh-key list` | `{"keys": [SSHKey, ...]}` | Lists registered SSH keys. |

This normalization applies only to these top-level collection envelopes. Nested
arrays and maps keep API null and omission semantics. `env reconcile` omits its
optional `actions` field when empty.

## Details and mutations

### Environment records

`env show`, `env start` (from an Image, from an Environment configuration, or on
resume), `env stop`, `env rm`, and `env delete` return an **Environment**
object. Fields include:

- Identity and configuration: `id`, `displayId`, `repositoryStorageId`,
  `environmentId`, `environmentName`, `image`, optional `alias`, and optional
  `instanceKey`.
- Lifecycle and runtime: `status`, `aggregateStatus`, `runtimeBackend`,
  workspace, home, and state paths, optional `workspaceRef`, container identity,
  timestamps, generation and reservation counts, and transition evidence.
- Execution context: `scope` (`kind`, `id`), `actor`, optional `identityError`,
  `ownerType`, and optional `ownerId`. `ownerType` and `ownerId` record creation
  provenance, not ownership.
- Safety seal: `seal`, containing `sealed`, `failedOperation`, `reason`, `at`,
  `storageGeneration`, and `lifecycleGeneration`.
- Optional API data: recovery state, Service definitions, realization identity,
  and Endpoint data when returned by the API.

`alias` is the normalized Environment alias when assigned, distinct from
`environmentName` (the Environment configuration name). `env start --alias
staging` sends `alias` in its create request, and aliases work as Environment
selectors with `--json`. IDs and `displayId` keep their normal meanings.

`env show --json` returns the Environment detail record directly without
fetching the extra Endpoint or process summaries shown in human output. Call
`env endpoints --json` and `env ps --json` separately so Environment inspection
does not depend on permissions or availability for those resources.

### Environment configurations, Services, Endpoints, and keys

- **Environment configuration** (`env config show`, `env config add`): `id`,
  `displayId`, `name`, `image`, optional setup, prebuild, latest revision,
  exposure, and Service definitions, `serviceTopologyRevision`, management and
  source ownership, `origin`, retirement state, and timestamps. Configuration
  identity is distinct from a realized Environment's identity.
- **Service** (`env service show`, `env service restart`, `env service volume
  replace`): identity, Environment and configuration IDs, `name`,
  `qualifiedName`, ownership, desired and topology revisions, provider kind and
  handles, `status`, `detail`, `diagnostics` (`code`, `detail`, `at`),
  `restartCount`, observation and lifecycle timestamps, and `volumes`. Each
  volume includes identity, `logicalVolumeId`, `persistence`,
  `storageGeneration`, provider handle, status and detail, loss timestamp, and
  replacement IDs.
- **Service logs** (`env service logs --json`): `{"logs":"..."}` containing the
  exact bounded log text, including embedded newlines. Empty logs return
  `{"logs":""}`. This command returns bounded data, not a live stream.
- **Endpoint** (`env expose`, `env unexpose`): `id`, `displayId`,
  `environmentInstanceId`, `provider`, `protocol`, `listener`, numeric `port`,
  `url`, `hostname`, `visibility`, `status`, `detail`, `action`, and timestamps.
  `action` distinguishes reuse from creation.
- **Provider** (`env providers --json`): `name`, `status`, `protocols`,
  `visibility`, and `description`.
- **SSHKey** (`env ssh-key add --json`): `id`, `displayId`, `name`,
  `fingerprint`, optional `comment`, `createdAt`, and `updatedAt`.
- **Deletions without a response record** (`env config remove`, `env ssh-key
  delete`): `{"target":"<supplied selector>","deleted":true}`. `target` is the
  original name or ID selector, not a newly resolved canonical ID.

### Reconciliation, processes, and background execution

- **`env reconcile`**: numeric `examined`, `skipped`, `present`, `markedLost`,
  `tombstoned`, `held`, `failed`, `inspectErrors`, `runtimeRootsExamined`,
  `runtimeRootOrphans`, `runtimeRootOrphansRemoved`, and
  `runtimeRootOrphansFailed`. Optional `actions` entries contain `instanceId`,
  `action`, and optional `displayId`, `environmentName`, `instanceKey`,
  `evidence`, and `error`.
- **`env quiesce`**: numeric `matched`, `terminated`, and `killed` counts.
- **Process** (`env ps --json`): `id`, `state`, boolean `background` and
  `keepRunning`, and optional `name`, `command` (string array), `owner`,
  `startedAt`, `finishedAt`, `exitCode`, and `error`.
- **`env exec --background --json`**: creation acknowledgement containing `id`
  (managed exec ID), `code` (zero on success), and optional `started`,
  `finished`, `signal`, `error`, and `stdinRead`. The acknowledgement confirms
  creation without waiting for the background command to finish. A rejected or
  malformed acknowledgement fails with no success object.

## Exceptions

`--json` is registered only on commands that implement it; `env` and its command
groups do not pass it down.

- Foreground `env exec` passes through command streams; `--json` requires
  `--background` and fails before starting a foreground command.
- `env connect` opens an interactive or raw command session and has no `--json`
  flag.
- `env proxy` carries raw SSH transport bytes and has no `--json` flag.
- `env ssh-config` writes SSH configuration text and has no `--json` flag.
- `env init` runs container control and lifecycle services and has no `--json`
  flag.

See [Environments](environments.md) for lifecycle states, API fields, and
command behavior.
