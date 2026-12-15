# Environments

An Environment configuration declares how Harbor starts an Environment: its
Image, Services, Endpoints, and retention policy. An Environment is one
running, writable place with a checked-out workspace where a User, command, or
Agent works.

See [Environment command JSON output](environment-json-output.md) for `--json`
shapes, [Environment permissions](../operate/authenticated-environments.md#rights-and-scope)
for entry and management rights, and
[What each Environment status allows](#what-each-environment-status-allows) for
lifecycle transitions.

## Starting with verbose progress

Pass `-v` (`--verbose`) to `hbr env start` to stream startup progress and Image
setup output to stderr as it arrives, including output before a setup failure:

```bash
hbr env start -v --image=hbr_automation --ref main
```

Verbose mode works with `--image`, named Environment configurations, and
Environment IDs. Stdout still prints only the Environment handle (or the
structured response with `--json`). Output reports the selected Image revision
on a cache hit or source fallback when no compatible revision exists. Only
stages actually reached are printed:

- A new Environment reconciles its checkout and runs the selected Image setup
  even after reusing a prepared Image revision.
- A stopped Environment resumes its retained container without re-running
  checkout or setup.
- A running Environment is reused directly.

The server continues a bounded startup even if the client disconnects.

The HTTP start endpoints accept `?progress=1` to return an
`application/x-ndjson` stream:

- `progress`: carries `text`.
- `output`: carries base64 `data` preserving raw bytes and multi-byte
  sequences split across chunks.
- `result`: terminal event carrying the original HTTP `status` and `body`
  (string).

Once streaming starts, the HTTP response status is `200`; callers must inspect
the terminal `result.status`. An interrupted stream without `result` does not
confirm success and must not be retried automatically. If a reader falls behind
the bounded queue, Harbor stops sending progress events, drops queued output,
and sends a warning before `result` if the connection stays open. Validation
errors before streaming starts return ordinary HTTP error responses.

## Configurations

Environment configurations are Repository-local resources.

| Field | Meaning |
| --- | --- |
| `id` | Stable UUID-backed identifier. |
| `display_id` | Typed short ID, such as `environment-d9e433ed`. |
| `name` | Repository-local name. `instances`, names ending in `.html`, `.json`, `.md`, or `.txt`, and names starting with `env-` or `environment-` are reserved. |
| `image` | Image reference (or Docker image for CLI-managed configurations). Must be **glibc**-based (Debian, Ubuntu, official `golang`, etc.) and include `git` and an SSH client on `PATH`. Alpine and other musl images are unsupported because Harbor injects its host `hbr` binary for runtime Git and control. Harbor fails closed if required tools are missing. |
| `idle_timeout` | Optional non-negative Go duration (such as `1h`) keeping the workspace and Services running after work and live holds drain. Omitted or `0s` allows immediate idle-stop. Excluded from the material fingerprint. |
| `expose` | Optional provider-typed Exposure block mapping listeners to container ports. See [Exposure](#exposure). |
| `services` | Compiled workload Service topology from nested `service` blocks. See [Workload Service topology](#workload-service-topology). |
| `service_topology_revision` | Deterministic SHA-256 revision of the canonical Service topology (independent of declaration order, map order, formatting, and Service binding names). |
| `managed_by` | `cli` or `file`. |
| `source_key` | `.hbr` binding for file-managed configurations. |
| `created_at`, `updated_at` | Creation and last update timestamps. |

### Managing CLI configurations

Create or replace a CLI-managed Environment configuration:

```bash
hbr env config add dev --repo my-repo --image golang:1.26 \
  --idle-timeout 1h \
  --exposure-provider tailscale \
  --exposure-hostname '{{ .Repository.HostnamePart }}-{{ .Instance.ShortID }}' \
  --https 8080 \
  --tcp 5432=5432
```

`--https` maps the provider HTTPS listener to a container port. Repeat `--tcp
<listener>=<container_port>` for TCP passthrough listeners.

`hbr env config add` (and the collection `POST` endpoint) replaces the whole
configuration and clears omitted material fields. To change only `idle_timeout`
without clearing setup, exposure, SSH keys, or Services, use:

```bash
hbr env config update dev --repo my-repo --idle-timeout 1h
```

Pass `0s` to clear `idle_timeout`. This command sends `{"idleTimeout":"1h"}` to
`POST /<repo>/environment-configurations/<name-or-id>/idle-timeout` and rejects
material fields. Edit file-managed and inline configurations in their `.hbr`
files.

List, inspect, and remove configurations:

```bash
hbr env config ls --repo my-repo
hbr env config show dev --repo my-repo
hbr env config rm dev --repo my-repo
```

Removing an Environment configuration does not delete existing Environments.

### Declaring configurations in `.hbr`

Declare file-managed Environment configurations inside `repo {}`:

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image container_image { source = "golang:1.26" }
  environment dev {
    image        = container_image
    idle_timeout = 1h

    expose = tailscale {
      hostname   = "{{ .Repository.HostnamePart }}-{{ .Instance.ShortID }}"
      https      = 8080
      "tcp:5432" = 5432
    }
  }
}
```

The block binding is the stable configuration identity and default external
name. Set `name` to use a different external name while keeping the stable
binding. See [identifiers and names](hbr-blocks.md#identifiers-and-names) for
rename limits.

### Reuse and Automation defaults

Harbor reuses an existing Environment only when its Repository, Environment
configuration (or inline Action), Actor, Scope, permissions, and execution
settings match. Changing any of these, changing the checkout path, or replacing
backing storage selects a new Environment. Checkout ref and commit are creation
provenance and do not change the material fingerprint.

The Repository checkout is the workspace inside that Environment and shares its
lifecycle. For Automation Runs, resolved Scope governs Environment lifetime:

- `event` Scope becomes deletion-eligible once derived work, reservations, and
  activations drain.
- Broader Scopes (`post`, `branch`, `automation`, `repository`, and `run`,
  which names the triggering Run rather than the executing Run) remain retained
  until explicit deletion or retention removes them.
- An Automation Action can override Scope selection with `environment_scope`.

Config-backed Runs snapshot the resolved Environment configuration when Harbor
creates the Run. Harbor observes material fingerprint drift without silently
replacing retained workspaces.

### Workload Service topology

Declare portable container Services as nested `service` blocks inside an
Environment configuration:

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image container_image { source = "debian:bookworm-slim" }
  environment dev {
    image = container_image

    service database {
      id          = "primary-database"
      image       = "postgres:18"
      environment = { POSTGRES_DB = "app" }
      secrets     = { POSTGRES_PASSWORD = "development-postgres-password" }
      ports       = [5432]

      volume data {
        path        = "/var/lib/postgresql/data"
        persistence = instance
      }

      readiness = tcp {
        port     = 5432
        timeout  = "30s"
        interval = "250ms"
      }
    }

    service application {
      id         = "application"
      image      = "example/app:1"
      command    = ["./app", "serve"]
      depends_on = [database]
      ports      = [8080]

      readiness = http {
        port = 8080
        path = "/ready"
      }
    }
  }
}
```

The block binding is a configuration-local handle used by `depends_on`. Keep
`id` stable if you rename the binding or display name. Service bindings, IDs,
and display names must each be unique within an Environment, and `depends_on`
must be acyclic.

| Field | Meaning |
| --- | --- |
| `id` | Required stable identity starting with an ASCII letter or digit, containing letters, digits, `.`, `_`, or `-`. |
| `name` | Optional display name; defaults to the block binding. `/` is reserved for owner-qualified names and rejected. |
| `image` | Required OCI image reference. |
| `command` | Optional argv list replacing the image command. |
| `environment` | Optional plain string-to-string map (`[A-Za-z_][A-Za-z0-9_]*` keys). Cannot overlap `secrets`. |
| `secrets` | Optional env-var-to-Secret-name map (`[A-Za-z_][A-Za-z0-9_]*` keys). |
| `depends_on` | Optional list of Service bindings. Requires `ready` in dependency order; controls lifecycle order only, not network access. |
| `ports` | Optional unique container ports (`1`-`65535`). Discovery metadata only; never publishes host ports. |
| `readiness` | Optional `tcp`, `http`, or `command` check with optional positive `timeout` and `interval`. `tcp` and `http` require a port listed in `ports`; `http` defaults `path` to `/`, requires a clean ASCII origin-form path, and does not follow redirects. `command` requires a non-empty `command` argv and records only exit status. |
| `volume <binding>` | Optional logical volume. `path` must be a canonical absolute container path below `/` (host mounts are forbidden). `persistence` is `ephemeral` (default) or `instance` (retained with the Environment). `read_only` defaults to `false`. Optional `id` overrides the binding as the logical volume ID. |

Harbor authorizes and resolves all Service Secret references before changing
provider resources. A missing Secret or unavailable Secret store fails
creation, reuse, or restart before mutating any container or volume. Restart
reuses one resolved snapshot across its stop and start steps. Each Secret value
is injected only into the declaring Service (never into the workspace, sibling
Services, compiled topology, Service records, diagnostics, or logs), and logs
and diagnostics redact the values actually injected into the live container
even if the Secret is later rotated or deleted.

Harbor rejects raw privilege, host networking, host mounts, devices, arbitrary
runtime arguments, resource limits, restart policies, and unsupported managed
kinds (only managed `docker` is supported).

### Managed Docker Service

Declare an Environment-owned Docker daemon inside a named or inline Environment
configuration:

```hbr
service docker {
  id = "docker"
  kind = docker {
    mode    = privileged
    storage = "30GiB"
  }
}
```

Two gates control access:

1. At start, Harbor checks `service.privileged` on the Repository for the
   Environment's acting Identity within its credential and Run limits.
   `repository_default` excludes it; grant it explicitly through
   [Policies and Grants](authority-declarations.md).
2. The Harbor server must set `HBR_MANAGED_DOCKER_PRIVILEGED=true`. When off,
   Harbor refuses the Service even if the Actor holds `service.privileged`.

`mode = rootless` is rejected. `storage` records a capacity request for
accounting; local Docker named volumes do not enforce a byte quota, so
Operators must monitor the host Docker data root.

Harbor provisions the privileged DinD container, readiness check (up to two
minutes for recovery after stop/start), an `instance`-persisted `docker-data`
volume, and an ephemeral `docker-socket` volume. The daemon listens only on its
private Unix socket (its default TCP listener is disabled).

The workspace receives only:

- the private socket volume and `DOCKER_HOST=unix:///run/hbr-docker/docker.sock`;
- `HBR_MANAGED_DOCKER_SHARED_ROOT=/run/hbr-docker/shared`, an
  Environment-private same-path subtree visible to both the workspace and
  daemon;
- `HBR_MANAGED_DOCKER_HOST`, the daemon's DNS alias on the Environment Service
  network for reaching nested published ports.

Harbor never mounts `/var/run/docker.sock` or `/tmp/hbr-d`, never grants the
workspace generic privilege or the daemon data volume, and never sets
`HBR_HOST_DOCKER_ROOT`.

Keep nested Docker bind-mount sources under `HBR_MANAGED_DOCKER_SHARED_ROOT`
(not `/tmp` or `/hbr`), because Docker resolves bind paths inside the managed
daemon's namespace:

```bash
test_root="$HBR_MANAGED_DOCKER_SHARED_ROOT/live-test"
go run main.go serve --repo-path "$test_root/repos" --listen-addr :18097
```

Images inside the managed daemon are daemon-local: build, load, or pull local
images into the managed daemon before referencing them. Nested published ports
stay private to the Environment Service network unless an Endpoint exposes
them. Stop and resume preserve the daemon container and `docker-data`; removing
the Environment removes the DinD container, both volumes, and all nested
containers, images, networks, volumes, and shared-root scratch state.

### Service runtime state

Each new Environment pins the canonical Service definitions and
`service_topology_revision` selected at creation; reuse reads that pinned
topology rather than newer Environment configuration changes.

Each Environment gets one isolated user-defined Docker bridge network. Workload
Services join it using their canonical Service name as a private DNS alias, and
the workspace joins the same network. Harbor never publishes host ports for
Services. Startup brings up required workload Services in dependency order
before the workspace; the Environment reaches aggregate-ready only when every
required workload Service is ready. Shutdown stops the workspace first, then
workload Services in reverse dependency order. Deletion removes Service
containers, their named volumes, and the private network.

Each Service runtime record (`service-` ID) tracks its definition ID (for
workload Services) or controller owner (for system Services such as
`exposure/tailscale`), display name, role, desired spec and topology revisions,
provider handles, status, timestamps, restart count, and diagnostics. Public
provider handle keys are restricted to canonical names:

- Docker Services: `containerId`, `containerName`, `networkId`
- Docker volumes: `volumeId`, `volumeName`
- VM Services: `vmId`, `unitName`, `processId`
- VM volumes: `diskId`, `datasetId`

Address a Service by its typed `service-` ID, owner-qualified name (such as
`exposure/tailscale`), or unambiguous bare name.

Logical volume records (`volume-` ID) track `logicalVolumeId`, persistence
(`ephemeral` or `instance`), positive `storageGeneration`, observed status, and
replacement lineage. Before starting a Service, Harbor verifies each required
`instance` volume's provider ID, ownership, persistence, and generation.
Missing or mismatched `instance` storage is marked data-lost and blocks start;
Harbor never silently creates an empty replacement under the old identity.
Missing `ephemeral` storage is recreated automatically.

Inspect and manage Services:

```bash
hbr env services env-d9e433ed
hbr env service show env-d9e433ed database
hbr env service show env-d9e433ed exposure/tailscale
hbr env service logs env-d9e433ed database --tail 200
hbr env service restart env-d9e433ed database
hbr env service volume replace env-d9e433ed database data
```

Corresponding HTTP routes:

```text
GET  /<repo>/environments/<environment>/services
GET  /<repo>/environments/<environment>/services/<service>.json
POST /<repo>/environments/<environment>/services/<service>/volumes/<volume>/replace
```

- **Restart** stops the selected Service and its transitive dependents in
  reverse dependency order, increments its restart count, and reconciles the
  pinned topology in start order.
- **Logs** return a bounded tail of the Service container's logs.
- **Volume replacement** applies only to the latest unreplaced, data-lost
  `instance` generation. Harbor stops the owning Service and its dependents,
  removes the stale container attachment, creates generation `N+1` linked to
  the lost generation, and reconciles the topology. The lost generation stays
  visible as audit evidence.

### Docker address pools for Environment networks

Because Harbor creates an isolated Docker network per Environment (usually
hosting only a workspace and a few Services), Docker's large default subnets
can exhaust private address space or overlap host routes. Configuring `/24`
subnets in `/etc/docker/daemon.json` gives each network 256 addresses while
conserving address space.

Before selecting a pool base, inspect every host interface, route (including
LAN, VPN, and Tailscale), and existing Docker network:

```bash
ip address show
ip route show table all
docker network inspect $(docker network ls -q) \
  --format '{{.Name}} {{range .IPAM.Config}}{{.Subnet}} {{end}}'
```

Choose a range that does not overlap any active or intermittent host or VPN
route. This example uses `10.240.0.0/16` split into 256 `/24` subnets:

```json
{
  "default-address-pools": [
    {
      "base": "10.240.0.0/16",
      "size": 24
    }
  ]
}
```

Apply the change as coordinated host maintenance:

1. Drain active Harbor Runs and record current Harbor and Docker health,
   routes, containers, networks, and daemon config.
2. Back up `/etc/docker/daemon.json` (if present) and merge
   `default-address-pools` into existing settings.
3. Validate the JSON and daemon config (`jq empty /etc/docker/daemon.json` and
   `dockerd --validate --config-file=/etc/docker/daemon.json` where supported).
4. Stop Harbor, restart Docker, then restart Harbor and verify both services.
5. Verify new network allocation with a temporary network, then test a new
   Harbor Environment with Services and Endpoints:

   ```bash
   docker network create hbr-address-pool-check
   docker network inspect hbr-address-pool-check \
     --format '{{range .IPAM.Config}}{{.Subnet}}{{end}}'
   docker network rm hbr-address-pool-check
   ```

`default-address-pools` applies only to newly created networks; existing
Environment networks keep their assigned subnets until removed through normal
lifecycle operations. Do not delete Environment networks just to force
reallocation. To roll back, drain Runs, restore the previous `daemon.json`,
validate it, and repeat the coordinated Docker and Harbor restart.

## Environments

Environments are runtime resources used by human sessions and Automation Runs
(both command and Agent Actions). Scope governs reuse and lifetime; Actor and
frozen permissions are recorded execution identity; creation provenance is
recorded separately.

| Field | Meaning |
| --- | --- |
| `id` | Stable UUID-backed identifier. |
| `display_id` | Typed short ID, such as `env-d9e433ed`. |
| `repository_storage_id` | Owning Repository storage identity. |
| `environment_id` | Source Environment configuration ID, or system ID for an inline Automation Environment. |
| `environment_name` | Configuration name at creation, or Automation name for an inline Environment. |
| `image` | Docker image used to run this Environment. |
| `status` | `created`, `running`, `unmanaged`, `stopped`, `lost`, or `deleted`. |
| `workspace_path` | In-container checkout path (also exposed as `HBR_WORKSPACE_PATH`). |
| `home_path` | Empty for Docker Environments (home comes from the image `USER`/`HOME`). |
| `state_root` | Host bookkeeping directory owned by Harbor. |
| `workspace_ref` | Branch or ref requested at creation. |
| `container_id`, `container_name` | Docker container ID (while running) and name (while running or stopped). |
| `runtime_backend` | `docker`. |
| `scope` | Typed ownership (`kind`, `id`): `event`, `automation`, `post`, `branch`, `run`, or `repository` (used for manual starts). |
| `actor` | Frozen execution Actor. |
| `identityError` | Diagnostic when Scope and Actor cannot be resolved. |
| `ownerType`, `ownerId` | Creation provenance (`manual` or `automation`, plus Automation ID), shown as `Created by`. Does not grant ownership. |
| `instance_key` | Opaque internal realization selector; do not parse. |
| `realizationIdentity` | Recorded Repository, configuration, Actor, Scope, permission and configuration fingerprints, and storage generation. |
| `lifecycleGeneration` | Starts at `1` and increments on every accepted status transition. |
| `observationGeneration` | Starts at `0` and increments only on accepted reconciler observations (stale observations are rejected). |
| `transitionActor`, `transitionCause`, `transitionCorrelationId` | Provenance of the last accepted lifecycle transition. |
| `bootstrapDiagnostic` | Bounded `hbr env init` failure tail retained on deleted records when startup fails before init connects. |
| `seal` | Safety seal object (`sealed`, `failedOperation`, `reason`, `at`, `storageGeneration`, `lifecycleGeneration`). |
| `last_used_at`, `created_at`, `updated_at` | Lifecycle timestamps (`connect` does not update `last_used_at`). |

### Starting and resuming

Start a new Environment from a Repository Image or named Environment
configuration, or resume a stopped Environment by ID or alias:

```bash
hbr env start --image=hbr_automation --ref main
hbr env start dev --repo my-repo --ref main
hbr env start env-d9e433ed
```

- `--image` names a Harbor Image in the Repository, not a raw Docker tag.
  Harbor prefers the newest compatible published Image revision and falls back
  to the Image's container source.
- `--ref` accepts a branch, tag, or commit SHA (must not start with `-` or
  contain whitespace). When omitted, Harbor checks out the Repository's default
  branch (`HEAD`).
- Manual starts freeze a Repository-scoped permission snapshot against the
  resolved ref before creating backing state. Stop and resume preserve those
  exact frozen permissions, the checkout, and the recorded Image revision
  without re-running setup; passing a conflicting `--ref` on resume fails.
- Every new Environment receives `HBR_WORKSPACE_PATH`, `HBR_WORKSPACE_REF` (for
  branch checkouts), `HBR_ENV_INSTANCE_ID`, `HBR_ENV_INSTANCE_NAME`,
  `HBR_RUNTIME_SOCKET`, and `HBR_RUNTIME_ROOT`.
- The container runs as the image `USER`. If the client times out during a long
  pull, check `hbr env ls` because the server continues the start.

### Instance display name and hostname

`HBR_ENV_INSTANCE_ID` holds the full Environment UUID. `HBR_ENV_INSTANCE_NAME`
holds its typed display handle (`env-` plus the first eight UUID characters,
such as `env-f3c409f1`). It identifies the Environment, not the Environment
configuration, and does not replace the full UUID in stored records.

New unaliased Docker containers use that display handle for `--hostname` and
`HOSTNAME`. Containers created with `--alias` use the alias for `hostname` and
`HOSTNAME`, while `HBR_ENV_INSTANCE_NAME` stays the `env-...` display handle.
Configured Action environment, Secrets, Service environment, and exec overrides
cannot replace these identity variables. Foreground exec, background exec, and
SSH sessions all inherit them.

Hostname is set at container creation: stopping, resuming, or reusing a
container keeps its original hostname and `HOSTNAME`. Create a new Environment
(exporting needed work first) to get a different hostname.

### Instance aliases

Assign an optional memorable alias when starting a manual Environment from an
Image or named configuration:

```sh
hbr env start --image=hbr_automation --ref main --alias staging
hbr env connect staging
hbr env show staging --json
```

All Environment commands (`start`, `stop`, `rm`, `show`, `connect`, `exec`,
`ps`, `services`, `endpoints`, `expose`, `unexpose`, `ssh-config`, `proxy`)
accept aliases alongside full UUIDs, typed IDs, and short IDs. When an alias
matches an Environment configuration name, `hbr env start` resolves the
existing Environment first; choose distinct names to avoid ambiguity. Supply
`--repo` when outside a checkout, because unscoped lookups reject aliases
shared across multiple Repositories.

Alias rules:

- Trimmed and lowercased, then validated as one DNS label of 1-63 ASCII
  letters, digits, or hyphens, with no leading or trailing hyphen (dots and
  underscores are rejected).
- Reserved values: `instances`, `self`, any `env-` prefix, and strings made
  only of hexadecimal digits and hyphens.
- Unique within a Repository among all non-deleted Environments (including
  `stopped` and `lost`). Deleting an Environment frees the alias for reuse
  while keeping it on the deleted audit record; use full IDs for audit queries.
- Immutable after creation. Passing a different `--alias` on resume fails. To
  assign or change an alias, export needed data, remove the old Environment,
  and start a new one.
- Selecting an Environment by alias grants no access; Harbor checks the
  caller's permissions and frozen execution limits.

For Tailscale exposure, the default requested hostname for an aliased
Environment is `<reponame>-<alias>`, and templates can use `.Instance.Alias`.
If `<reponame>-<alias>` exceeds 63 characters, configure a shorter explicit
exposure hostname. Check `hbr env endpoints <alias>` for the actual assigned
URL.

### Durable storage and injected CLI

An Environment's workspace (`HBR_WORKSPACE_PATH`) and image home live in the
Docker container's writable layer. Harbor clones or fetches the checkout over
the runtime Git remote (`ssh://git@hbr-runtime/<storage-id>.git` via
`hbr runtime proxy-ssh` on `HBR_RUNTIME_SOCKET`). Stopping keeps the writable
layer; deleting removes it along with any `instance`-owned Service data.
Commits, Posts, and Agent thread records live in Harbor and survive container
deletion, so commit work before ending a Run.

Harbor injects `hbr` via a read-only mount at `/hbr/bin/hbr`, keeping it
available in direct commands and Bash login, non-login, and interactive shells
even if image startup files reset `PATH`. On every stopped-to-running
transition (including automatic starts for Runs), Harbor selects the `hbr`
build of the server performing that start while keeping the container, writable
layer, workspace, installed tools, Image selection, and frozen permissions
intact. Reusing an already running Environment or restarting `hbr serve` leaves
the running executable unchanged.

### Inspecting, connecting, and running commands

```bash
hbr env ls --repo my-repo
hbr env ls --repo my-repo --all
hbr env ls --repo my-repo --status running --json
hbr env show env-d9e433ed --repo my-repo
hbr env ps env-d9e433ed --repo my-repo
hbr env connect env-d9e433ed --repo my-repo
hbr env connect env-d9e433ed --repo my-repo -- go test ./...
hbr env exec env-d9e433ed --repo my-repo -- go test ./...
```

`hbr env ls` shows Environments started by the caller by default; add `--all`
for other readable Environments. `--status`, `--owner`, and `--name` filter on
the server and can be combined. `hbr env show` includes starter and entry
records, active managed processes, lifecycle/observation generations,
transition provenance, and seal state.

Inside containers, `hbr env init` runs as PID 1, connects outbound to
`/hbr-control/control.sock`, supervises managed child processes, forwards
signals, reaps children, and tracks exit state. `connect`, SSH, and `exec` all
use this control channel rather than `docker exec`.

- **`hbr env ps`** queries `hbr env init` for retained managed processes (ID,
  optional name, state or exit code, background/`keep-running` flags, and
  command, including helpers like `codex exec-server`). Inside an Environment,
  omit the target or pass `self`; outside, pass an Environment ID or alias.
- **`hbr env connect`** opens an interactive shell (raw TTY with resize
  forwarding when stdin and stdout are terminals, or streaming pipes when
  scripted). Without a command, it starts the image user's `/etc/passwd` shell
  (see [Control socket](#control-socket)). Passing a configuration name fails
  with guidance to pick or start an Environment.
- **Session resilience**: `connect` and foreground `exec` use framed session
  attachments that retry transport drops for up to two minutes using the
  original command ID and byte offsets (resume-only; missing state never
  spawns a replacement). Client input buffers up to 64 KiB; foreground sessions
  retain up to 64 MiB per output channel; background sessions keep rolling
  4 MiB logs. HTTP body EOF detaches while stdin half-close preserves
  application EOF. Server restarts can preserve live sessions; restarting
  `hbr env init` or the Environment loses them.

### Working inside an Environment

Inside a manual or Run-backed Environment, `hbr` uses the injected Runtime
socket with the admitted caller's permissions and never falls back to public
credentials:

```bash
hbr env show
hbr env services
hbr env ps
hbr env exec --background --name preview --keep-running -- <command>
hbr env expose --https 8097
hbr env endpoints
hbr env unexpose --https
```

Omitting the Environment selector targets the authenticated current
Environment; explicit IDs or aliases select that target subject to permissions
and frozen execution limits. Local environment variables cannot change the
socket's caller. With `unexpose`, omit the Environment and pass `--https` or
`--tcp`; to target by Endpoint ID, pass both Environment and Endpoint IDs.

Required permissions (inside and outside an Environment, subject to frozen
execution limits):

| Permission | Operations |
| --- | --- |
| `environment.read` | List and inspect Environments, configurations, Services, processes, and Endpoints. |
| `environment.enter` | `connect`, `exec`, SSH, Service logs/mutations, and `quiesce`. |
| `environment.expose` | `expose` and `unexpose`. |
| `environment.manage` | `start`, `stop`, `rm`, and `reconcile`. |
| `environment.configure` | Add, update, and remove CLI-managed Environment configurations. |

An Automation-created Environment keeps the creating Run's selected Identity
and frozen permission limits. After the Run ends, terminal and SSH sessions
use that Environment identity without claiming an active Run. Current Grants
still apply, and a separate login inside the Environment is unnecessary.

A manual Environment binds its Runtime caller to the User who started it. Its
permissions are that User's current Grants in the Environment's Repository plus
any Grants issued to that User in that exact Environment, intersected with
saved token limits and frozen capabilities. Revoking a supporting Grant denies
later operations; manual sessions never borrow an Automation's Grants.

If an operation inside a manual Environment is refused (including on another
Repository or installation), Harbor prints a Grant request for that User in
that Environment. Anyone holding the permission can approve it from their own
sign-in; the Environment cannot approve permissions it lacks. Approval permits
retrying in that Environment alone (including for another User who entered it).
Stopping and restarting preserves the Grant. Removing the Environment revokes
it with reason `"the Environment was removed"` and records `grant_revoked` once
per involved Repository. Environment-scoped Grants have no default expiry unless
one is set explicitly.

### Background processes and quiescing

With Run provenance, ordinary `--background` processes belong to the Run and
end when the Run finishes. Pass `--background --keep-running` to transfer
ownership to the Environment so a preview or demo server outlives the Run.
Manual background processes always belong to the Environment. Process records
preserve `originRun` and `originAttempt` for tracing without granting
permission. Invalid or expired Run provenance fails closed.

Drain `--keep-running` processes gracefully:

```bash
hbr env quiesce env-d9e433ed --repo my-repo --timeout 1m
```

`quiesce` sends `SIGTERM` to every running `--background --keep-running`
process, waits for `--timeout`, and sends `SIGKILL` to survivors. It succeeds
only when `hbr env init` confirms all selected processes exited (with no
matching processes, it is a no-op). Foreground commands, interactive sessions,
ordinary background commands, Endpoints, and the filesystem are unaffected.

### Idle shutdown, stop, and removal

Harbor automatically stops an idle Environment (workspace and Services) once no
Run is active or waiting, no managed process or session is active, and no
Endpoint is exposed. Three things act as explicit live holds:

- A manual `hbr env start` (stays running until `hbr env stop`).
- Any exposed Endpoint (stays live until `hbr env unexpose` or explicit stop).
- Any running `--background --keep-running` process (stays live until it exits
  or is quiesced).

A post-close `quiesce_environment` Automation drains and stops all Actor-scoped
Environments for that Post, including their Endpoints, regardless of holds.
Without that Automation, closing a Post does not override an explicit hold.

When `idle_timeout` is set on the Environment configuration (or inline
`environment { ... }`), Harbor keeps the Environment and its Services running
for that grace period after all work and holds drain:

- A periodic pass every 30 seconds records the first confirmed idle time and
  checks expiry on later passes (so shutdown can lag expiry by up to 30
  seconds).
- New admissions, active processes, sessions, or Endpoints clear the idle
  clock; server restarts preserve an existing clock and deadline.
- Editing `idle_timeout` takes effect on the next pass without changing
  material fingerprints, workspaces, or Agent threads; shortening it can make
  an idle Environment eligible immediately, while removing the configuration
  reverts to immediate eligibility.
- Explicit stop, delete, and `quiesce_environment` bypass the grace period. The
  grace period does not extend Run process lifetime or Run credentials.

Stop or permanently remove an Environment:

```bash
hbr env stop env-d9e433ed --repo my-repo
hbr env rm env-d9e433ed --repo my-repo
```

- **Stop** shuts down the workspace and then Services in reverse dependency
  order, keeping the container writable layer and `instance` volumes. It
  verifies both workspace and Service state even if already marked stopped, and
  still succeeds if the container was removed outside Harbor.
- **Remove** deletes the container, writable layer, and Service data, marks the
  Environment `deleted`, and clears runtime identity. Deletion is permanent;
  repeated deletes are no-ops, and short-ID lookups match only non-deleted
  Environments.

If an Environment becomes `unmanaged` (live container without an active control
session), its workspace and Endpoints stay live and protected from retention.
Harbor periodically attempts to recover control back to `running`. You can also
recover manually by running `hbr env stop` and then `hbr env start` (or
re-triggering the Automation for an Automation-owned Environment).

### Sealed Environments

Harbor seals an Environment when a failed mutation or cleanup leaves it unable
to confirm consistent backing state. Sealing sits alongside `status` (it does
not replace `running` or `stopped`) and blocks ordinary reuse and mutations.

Every Environment API response includes `seal` (`sealed`, plus `failedOperation`,
`reason`, `at`, `storageGeneration`, and `lifecycleGeneration` when sealed):

- **Stop-uncertainty seal**: created if a dispatched stop fails or times out
  (including during Service restart or volume replacement). Repeat `hbr env
  stop <environment>` to perform verified aggregate stop recovery and clear the
  seal.
- **`service-mutation` or other lifecycle seal**: created when another
  mutation (start, create, delete, or system-Service action) ends with
  unverified completion. Stop cannot clear it. Inspect the Environment with
  `hbr env show <environment> --repo <repo>`, recover any needed data from
  backing state, and discard the Environment explicitly with `hbr env rm
  <environment> --repo <repo>`.

Read failures before provider mutation never create a seal. There is no
force-unseal command because removing a sealed Environment can permanently
delete retained workspace and Service data.

### Reconcile missing containers

If Environment creation fails because Docker cannot allocate a non-overlapping
subnet, see
[Docker address pools for Environment networks](#docker-address-pools-for-environment-networks)
rather than deleting existing networks.

When containers are removed outside Harbor (manual `docker rm`, host cleanup,
or daemon wipe), Environment records stay `stopped` until reuse or
reconciliation marks them `lost`:

```bash
hbr env reconcile --repo my-repo
```

This sends `POST /{repo}/environments/reconcile`. Ordinary callers require
`environment.read` and `environment.manage`; their pass protects sealed
Environments and never sweeps installation-wide runtime roots. The Operator
channel can include sealed records and global runtime-root cleanup.

Reconciliation:

- examines only `stopped` and `lost` Environments (skipping `created` and
  `running`);
- marks an idle `stopped` Environment `lost` when its container is definitively
  absent;
- tombstones idle `lost` records so the realization key is free for a fresh
  start;
- leaves present containers and active (`held`) Runs untouched;
- treats Docker daemon errors as inspect failures rather than missing
  containers.

Every startup, periodic, and manual reconciliation pass carries a UUID
correlation ID (`correlationId` in API responses, `correlation_id` and
`reconcile_cause` in logs, and `transitionCorrelationId` on updated records).
The CLI prints `examined`, `skipped`, `present`, `marked lost`, `tombstoned`,
`held`, `failed`, and `inspect errors` counters plus a per-Environment action
table.

## What each Environment status allows

An Environment's saved `status` determines which actions are safe. In the table
below, **Use** means attaching work, and **Rebuild** means replacing or
changing backing resources.

| Status | Meaning | Use | Start | Stop | Rebuild | Delete |
| --- | --- | --- | --- | --- | --- | --- |
| `created` | Record and workspace created; container not yet running. | Yes | Yes | Yes | Yes | Yes |
| `running` | Backing container expected to be running. | Yes | Already running | Yes | When idle | When idle |
| `stopped` | Environment intact; backing container stopped. | Yes (starts if needed) | Yes | Already stopped | Yes | Yes |
| `unmanaged` | Backing exists without a reliable control session. | Yes (recovers control first) | Yes | Yes | Yes | Yes |
| `lost` | Backing resources missing or untrusted. | No | No | No | No | Yes (cleans up record and remnants) |
| `deleted` | Cleanup finished; terminal state. | No | No | No | No | Already deleted |

Even when status permits an action, Harbor blocks conflicting operations:

- Active work blocks rebuilding or deleting backing resources.
- An in-progress rebuild, cleanup, or deletion blocks new work and concurrent
  lifecycle mutations.
- A seal blocks use and rebuild until recovered (or deleted via `hbr env rm`).

Background checks mark an Environment `lost` only while it is idle; a caller
attaching to the Environment can also mark it `lost` if it directly confirms
the container is gone.

Quiescing processes does not change the saved Environment status: a quiesced
Environment can remain `running`. On a `stopped` Environment, `quiesce` is a
no-op; on `created`, `lost`, or `deleted`, it is unavailable; on `unmanaged`,
Harbor must recover control first.

## Retention

Declare Environment retention policies as nested `retention` blocks inside an
`environment` configuration. Multiple blocks act as alternatives: matching any
`keep` block protects the Environment; matching a `quota` block assigns it to
that bucket; matching no block keeps it forever.

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image container_image { source = "hbr-automation:local" }
  environment assigned_tug_post {
    image = container_image

    retention open_posts {
      match {
        post.status == "open"
      }
      action = keep
    }

    retention closed_posts {
      match {
        post.status == "closed"
      }
      action       = quota
      bucket       = "closed-posts"
      quota        = 20GiB
      delete_order = least_recently_used
      max_idle     = 24h
    }
  }
}
```

| Field | Meaning |
| --- | --- |
| `match` | Optional AND block using Condition operators (`==`, `!=`, `in`, `not in`, `contains`, `not contains`, `exists`, `absent`). |
| `action` | Required: `keep` (normalized to `keep_forever`), `keep_forever`, or `quota`. |
| `bucket` | Optional quota bucket label; defaults to the `retention` block binding. Rules sharing a bucket must not declare conflicting `quota`, `delete_order`, or `max_idle` values. |
| `quota` | Target retained bytes for a `quota` bucket. Prefer binary literals (`512MiB`, `5GiB`); decimal `KB`, `MB`, `GB` are accepted. Protection rules such as `min_idle` can leave a bucket temporarily above quota. |
| `delete_order` | `oldest` (default) or `least_recently_used`. |
| `max_idle` | Optional duration (such as `24h`) selecting idle Environments for deletion even when the bucket is under quota. |
| `min_idle` | Optional duration protecting recently used Environments from `quota` and `max_idle` deletion. |
| `min_age` | Accepted for configuration compatibility; does not delay deletion. |

Supported matcher fields:

- **Environment**: `instance.status` (`created`, `running`, `unmanaged`,
  `stopped`, `deleted`), `instance.owner_type` (`manual` or `automation`),
  `instance.owner_id`, `instance.scope.kind`, `instance.scope.id`,
  `instance.actor`, `instance.last_used_at` (RFC3339), `instance.size_bytes`
  (decimal string of Docker writable layer `SizeRw`, excluding shared image
  layers), `instance.backend` (`docker`), `instance.size_source`
  (`docker-size-rw`).
- **Automation and Run**: `automation.id`, `automation.name`, `run.id`,
  `run.short_id`, plus live-refreshed `run.status`, `run.reason_code`, and
  `run.reason_message` when `run.id` is available.
- **Post**: `post.id`, plus live-refreshed `post.status` (if unavailable,
  Harbor protects the Environment under `post-status-unavailable`).

The planner never deletes `running` or manual Environments.

Preview and run retention:

```bash
hbr retention preview --repo my-repo
hbr retention run --repo my-repo
```

You can also expire terminal Run records with `run_retention` inside `repo {}`:

```hbr
repo {
  run_retention terminal_runs {
    action   = quota
    max_idle = 168h
    quota    = 0B

    match {
      run.status in ["succeeded", "failed", "dead", "canceled", "interrupted", "superseded"]
    }
  }
}
```

Interrupted Runs stay protected while retry attempts remain. Run retention
deletes Run execution rows, logs, and Run associations; it never deletes Posts,
Messages, Events, Branch post review records, or Git objects.

Before planning deletions, `hbr retention run` reconciles quiescent Environment
records and tombstones ordinary `stopped` or `lost` records whose container is
definitively gone (the periodic reconciler performs the same convergence). If a
sealed Environment's container is missing, retention reports it as
protected/skipped with its seal evidence and `hbr env show`/`hbr env rm`
guidance without unsealing or deleting it. Other Docker inventory failures
(unreadable `SizeRw`, daemon outages, unexpected inspect errors) fail planning
closed with no deletions. `hbr retention run` exits zero when cleanup succeeds
with protected/skipped items, and non-zero on deletion or Image GC failures.

### Docker inventory races and disk pressure

Retention verifies ownership labels and storage generation for each container
and Service volume before accepting sizes. Writable-layer bytes come from
`docker inspect --size`; Service volume bytes come from the Docker Engine API
`GET /system/df?type=volume` (API versions 1.42-1.51), measuring logical file
bytes without scanning images or build cache. Unsupported daemons or incomplete
volume evidence fail planning closed.

For transient missing-snapshot errors (`snapshotter.Usage ... lstat ... no such
file or directory`), Harbor retries the full observation up to three times
(waiting 50 ms then 100 ms, with a 30-second per-command timeout and 45-second
total deadline). Ownership, permission, invalid-size, and repeated missing-path
errors fail planning closed. Preview only observes; execution enters deletion
only after planning succeeds.

Under severe disk pressure, an Operator should:

1. Inspect the named Environment and its Services (`hbr env show` and
   `hbr env services`) and verify actual Docker state; a `stopped` row does not
   prove every Service stopped.
2. Pause new admissions, let active writers finish, and stop agreed workloads.
3. If disk space is too low to observe safely, add capacity or remove unrelated
   disposable data. Never delete Docker snapshot directories, edit volume
   ownership labels, run broad volume prunes, or substitute zero sizes.
4. Re-run `hbr retention preview --repo <repo>`, review the complete plan, then
   run `hbr retention run --repo <repo>`. Persistent errors require daemon or
   storage diagnosis.

## Exposure

Exposure publishes a port inside an Environment to clients outside the host,
producing a reachable **Endpoint**. By default, Environments publish nothing.

### Providers

Exposure Providers are host-level Operator configuration bound to host Secrets;
Repositories reference providers by name and never read provider credentials.

| Provider | Status | Produces | Visibility |
| --- | --- | --- | --- |
| `tailscale` | Available when configured | HTTPS, TCP | `tailnet` |
| `host-proxy` | Not yet available | HTTPS (`Host`-routed on an Operator domain) | `public` |
| `cloudflare` | Not yet available | HTTPS (account-gated) | `public` |

List configured providers (requires `diagnostics.read` on `@installation`):

```bash
hbr env providers
```

An `expose` declaration naming an unconfigured provider leaves its Endpoint in
`error` status with an explanatory `detail`.

### Configuring the Tailscale provider

Store a Tailscale auth key as a host Secret (prefer a tagged, ephemeral,
pre-authorized key):

```bash
HBR_SECRET_VALUE=tskey-auth-xxxxxxxx hbr secrets add tailscale-auth --kind tailscale-auth-key
```

Enable the provider on `hbr serve` (repeat `--exposure-provider` for multiple
providers):

```bash
hbr serve --repo-path <path> \
  --exposure-provider tailscale \
  --tailscale-auth-key-secret tailscale-auth
```

No Tailscale API token is required: Harbor reads the tailnet MagicDNS suffix
and assigned node name directly from the sidecar's local API.

### Declaring exposure

Declare `expose` on an Environment configuration to apply it automatically to
every Environment started from that configuration:

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image container_image { source = "golang:1.26" }
  environment dev {
    image = container_image

    expose = tailscale {
      hostname   = "{{ .Repository.HostnamePart }}-{{ .Instance.ShortID }}"
      https      = 8080
      "tcp:5432" = 5432
    }
  }
}
```

Port mappings read `listener = container_port`:

- `https = <port>`: publishes one container port on tailnet port 443 with TLS
  termination (`https://<hostname>.<tailnet>.ts.net/`). At most one `https`
  entry per configuration.
- `"tcp:<n>" = <port>`: forwards tailnet TCP port `<n>` as raw passthrough
  (`<hostname>.<tailnet>.ts.net:<n>`). Use for databases or secondary HTTP
  services (SSH uses [SSH and editor access](#ssh-and-editor-access), not a
  `tcp` mapping). Quote non-identifier keys such as `"tcp:5432"`.

`hostname` is an optional Go template normalized to a lowercase DNS label
(`a-z0-9-`). When omitted, Harbor derives a name from the Repository and
Environment short ID (or alias). Available template fields:

- `.Repository.Name`, `.Repository.StorageID`, `.Repository.ShortID`,
  `.Repository.HostnamePart`
- `.Environment.ID`, `.Environment.DisplayID`, `.Environment.HostnamePart`,
  `.Environment.EnvironmentName`, `.Environment.EnvironmentHostnamePart`
- `.Instance.ShortID`, `.Instance.Alias`

Prefer `*HostnamePart` fields when names can contain `/`, `.`, or spaces.

### Endpoints

An Endpoint tracks one published listener for an Environment. Stopping or
removing the Environment releases its Endpoints and tears down the routes.

| Field | Meaning |
| --- | --- |
| `id` | Stable identifier. |
| `provider` | Owning Exposure Provider. |
| `protocol` | `https` or `tcp`. |
| `listener` | Client-facing port (`443` for `https`, `<n>` for `tcp:<n>`). |
| `port` | Target container port. |
| `url` | Reachable address, such as `https://dev-env-d9e433ed.tucuxi-eel.ts.net`. |
| `hostname` | Provider-assigned hostname (may include a disambiguation suffix). |
| `visibility` | `tailnet` or `public`. |
| `status` | `pending`, `ready`, `error`, `releasing`, or `released`. |
| `detail` | Human-readable status reason. |

Starting from a configuration reconciles its declared exposures automatically;
starting with `--image` publishes nothing by default. Expose, list, or unexpose
ports on a running Environment ad hoc:

```bash
hbr env expose env-d9e433ed --repo my-repo --https 8080
hbr env expose env-d9e433ed --repo my-repo --tcp 5432=5432
hbr env endpoints env-d9e433ed --repo my-repo
hbr env unexpose env-d9e433ed --repo my-repo --tcp 5432
```

- **Idempotency**: repeating `hbr env expose` with the same Environment,
  provider, protocol, listener, target port, visibility, and explicit hostname
  reuses a ready Endpoint or repairs an unhealthy one without changing its ID
  or URL (reporting `action` as `created`, `reused`, or `repaired`).
- **One active declaration per listener**: changing target port, protocol,
  visibility, or hostname requires `hbr env unexpose` first. Tailscale accepts
  only `tailnet` visibility and rejects `public`.
- **Failure withdrawal**: a failed new exposure marks the Endpoint `releasing`,
  attempts to restore prior active Endpoints, and retries cleanup in the
  background until `released` without reapplying the failed request. Retrying
  an existing Endpoint preserves its identity even if repair fails.
- **Timeouts and readiness**: `expose` and `unexpose` allow up to five minutes
  for provider lifecycle work. `ready` means the provider configured the route
  (for Tailscale, node status and `tailscale serve` succeeded); it does not
  prove the application inside the container is healthy or externally
  reachable.

### How the Tailscale provider works

Harbor runs at most one ephemeral userspace `tailscaled` sidecar container and
one tailnet node per Environment, sharing the workspace container's network
namespace (`localhost:<port>` in the sidecar reaches `0.0.0.0:<port>` in the
workspace). The workspace image does not need Tailscale, and the Tailscale auth
key never enters the workspace container.

While any Tailscale Endpoint exists, Harbor tracks the sidecar as the
controller-owned system Service `exposure/tailscale`:

```bash
hbr env service show env-d9e433ed exposure/tailscale
hbr env service logs env-d9e433ed exposure/tailscale --tail 100
hbr env service restart env-d9e433ed exposure/tailscale
```

System Service health gates its Endpoints, not workload Environment readiness.
Restarting `exposure/tailscale` shares the Endpoint reconciliation lock and
marks affected Endpoints `error` if the restart fails. Releasing one Endpoint
reconfigures the sidecar; releasing the final Endpoint removes it. On stop or
deletion, Harbor allows bounded time for Tailscale logout before removing the
sidecar, recording a `forced_cleanup` diagnostic if forced removal was needed.

MagicDNS names are flat labels (`<hostname>.<tailnet>.ts.net`) and do not
support nested subdomains.

## Control socket

Every running Environment receives one per-Environment Unix control socket
created by `hbr serve` at `/var/tmp/hbr-env-control/<Environment>/control.sock`
and bind-mounted into the container at `/hbr-control`. `hbr env init` connects
outbound to `/hbr-control/control.sock` with an HTTP upgrade:

```text
GET /agent/connect
Connection: Upgrade
Upgrade: hbr-env-control/1
```

Over that upgraded connection, Harbor multiplexes named streams (`exec`, `ssh`)
with per-stream flow control so a slow stream cannot stall others; unknown
operations reset with an error. `hbr serve` acts as a restartable relay while
`hbr env init` reconnects outbound when the server restarts.

Keep these roles distinct:

- **Control socket**: per-Environment channel between `hbr serve` and
  `hbr env init`.
- **Environment SSH**: one stream operation over the control socket.
- **`hbr env connect`**: a managed-exec TTY session over the control socket.
  With no command, Harbor reads the active image user's `/etc/passwd` shell and
  starts it with `-i` (falling back to `/bin/sh` if missing, non-absolute, or
  not executable; `$SHELL` is ignored). Explicit command arguments run
  directly. Interactive terminals forward only `TERM` (defaulting to `xterm`),
  `COLORTERM`, `LANG`, and `LC_*`; minimal images may need `ncurses-term` for
  other terminal types.
- **Exposure Providers**: publish network traffic to clients; separate from the
  control socket.

## SSH and editor access

SSH (including editor remotes such as VSCode Remote-SSH) runs through an
init-owned SSH handler inside the container rather than an image `sshd` or a
`"tcp:22"` exposure. `hbr serve` relays opaque SSH bytes without terminating
SSH.

```bash
hbr auth setup-ssh
hbr env ssh-key add laptop --public-key-file ~/.ssh/id_ed25519.pub
hbr env ssh-key ls
hbr env ssh-key rm envkey-<id>
hbr env ssh-config env-d9e433ed --repo my-repo
hbr env proxy --stdio env-d9e433ed --repo my-repo
```

To open an Environment from the Harbor web interface, first run
`hbr auth setup-ssh` on your computer and install the VS Code Remote - SSH
extension. The Environment page and Post sidebar show **Open in VS Code**
when you hold `environment.read` and `environment.enter`. Run-owned
Environments also require `identity.act` when entering as another Actor.
Stopped Environments require Repository `environment.manage` and `git.read`.
Clicking the link opens the Environment's workspace in desktop VS Code and
resumes a stopped Environment automatically.

SSH keys are optional for starting an Environment and unnecessary for
`hbr env connect` or `hbr env exec`. `hbr env ssh-key` manages your account's
public keys (key names can repeat across accounts; the Operator channel has its
own namespace). Manual Environments receive their starter's keys at start.
Authenticated SSH tunnels authorize only the admitted caller's account keys per
session, including delegated entrants and authorized entry to Run-owned
Environments, without exposing Operator keys. Adding a key enables subsequent
SSH connections without restarting the Environment; existing connections
continue. Registering a key never grants access by itself: SSH still requires
live `environment.read` and `environment.enter` permissions, plus `identity.act`
when entering a Run-owned Environment as another Actor.

Commandless SSH sessions use the same `/etc/passwd` shell and `/bin/sh`
fallback as `hbr env connect`. Remote commands are passed unmodified as a
single argument to `-c`.

Append `ssh-config` output to `~/.ssh/config` to connect directly or from
VSCode Remote-SSH:

```bash
hbr env ssh-config env-d9e433ed --repo my-repo >> ~/.ssh/config
ssh dev-env-d9e433ed
```

`ssh-config` emits a per-Environment alias (`dev-env-<short-id>`, customizable
with `--host <alias>`) and sets `HostKeyAlias` to that same value so OpenSSH
tracks each Environment's host key independently. Deleting and recreating an
Environment creates a new alias and host key; restarting preserves both. VSCode
Remote-SSH installs into `$HOME/.vscode-server` and persists with the
Environment.

By default, `ssh-config` configures a `ProxyCommand` invoking `hbr env proxy
--stdio` over the control socket. When an Environment advertises a ready
Tailscale SSH Endpoint (`provider=tailscale`, `protocol=ssh`, `status=ready`),
`ssh-config` emits the direct Tailscale path instead while keeping `Host` and
`HostKeyAlias`.

SSH sessions support reconnection across `hbr serve` restarts (`ssh-session`
and `ssh-session-resume`, requiring `env-session-v1`, `env-session-ssh-v1`, and
`env-session-ssh-resume-v1`):

- Output retention is 4 MiB per session with backpressure; offsets outside the
  retained window fail rather than dropping bytes.
- Completed session state is kept for 24 hours by default.
- `hbr env proxy --stdio` buffers unacknowledged input and replays it on
  reconnect.
- Resuming never starts a replacement session; after an `hbr env init` restart
  or retention expiry, reconnection returns replay-lost and requires a new SSH
  connection.

## Server-held SSH agent

An Environment configuration accepts `"sshAgent": {"keys":
["repo:deployment-key"]}` in JSON or `ssh_agent { keys =
["repo:deployment-key"] }` in `.hbr` Configuration. The selection is preserved
in Run snapshots and material identity. See
[Use server-held SSH keys](../operate/environment-ssh-agent.md) for key
formats, permissions, limits, and lifecycle behavior.

## Current limits

- Environment configurations support Docker images only.
- `tailscale` is the only available Exposure Provider; `host-proxy` and
  `cloudflare` are not yet available.
- `hbr env connect` is an HTTP-mediated session; use
  [SSH and editor access](#ssh-and-editor-access) for SSH and editor remotes.
- Devcontainer configuration parsing is not supported.
