# Run runtime reference

This reference defines the contract between Harbor and a process executing
inside a Run's Environment. See [Automations](../automations.md) for the
concept guide and [Runs](runs.md) for the Run model.

Harbor executes Automation work inside a managed Environment, such as a
container. Processes in the Environment can use `hbr` without installing `hbr`
in user Images or opening direct network access to the Harbor server.

## Runtime model

A Run has three parts:

- `hbr serve`: owns Repositories, Automation definitions, Run records,
  authentication, and the public API.
- Runner: prepares the workspace, starts the Environment, streams logs, and
  collects results and Artifacts. It runs inside `hbr serve` or as `hbr worker`
  on another host.
- Environment runtime: executes the Automation command or Agent workspace
  operations.

The Environment talks to Harbor through a local runtime proxy served by the
runner. It does not need broad credentials or direct network access to the
public Harbor API.

## Environment

Command and Agent Automation Runs provide:

- A checked-out Repository at `HBR_WORKSPACE_PATH` in the container writable
  layer.
- Runtime metadata environment variables listed below.
- User-configured environment variables from the Automation.
- User-selected Secrets exposed as environment variables.

For command Automations, Harbor runs the command inside the Environment as a
foreground managed exec. The Environment container starts `hbr env init` as its
root process, and the runner starts the command over the Environment control
socket.

For Agent Automations, Harbor runs the Agent's Backend on the server host
outside the Environment. The Environment needs neither Codex nor Claude Code
installed:

- On `codex`, Harbor starts a Codex exec-server inside the Environment, and
  Codex runs commands and edits files through it.
- On `claude`, Claude Code has no built-in tools. Harbor supplies `bash`,
  `read`, `write`, and `edit` tools that execute inside the Environment as
  managed execs owned by the Run.

### Runtime environment variables

Harbor sets these variables so Run code can distinguish immutable trigger
metadata from mutable checkout state:

- `HBR_EVENT_PATH`: path to the JSON file holding the delivered Event input
  (`id`, `type`, `payload`, and optional `post` and `message` records). Harbor
  reads current resource text at attempt start, bounds Message membership by
  the triggering Event, and refreshes the file for each Run, including Runs in
  a retained Environment.
- `HBR_WORKSPACE_PATH`: concrete checkout directory for this Environment,
  preserved on reuse.
- `HBR_TRIGGER_REF`: Event or request ref that triggered the Run, when known.
- `HBR_TRIGGER_COMMIT`: Event or request commit that triggered the Run, when
  known.
- `HBR_WORKSPACE_REF`: initially selected full branch ref. When absent, the
  workspace starts detached.
- `HBR_ENV_INSTANCE_ID`: UUID of the Environment hosting the Run.
  `hbr env exec -- <command>` uses this value to identify the target
  Environment.
- `HBR_ENV_INSTANCE_NAME`: Environment display handle, `env-` plus the first
  eight UUID characters (such as `env-f3c409f1`), not the Environment
  configuration name.
- `HBR_AUTOMATION_NAME`: Automation name captured in the Run snapshot.
- `HBR_ACTION_NAME`: stable Action slot name in the snapshot (`action` for
  single-action Automations; not a display label).
- `HBR_ACTION_TYPE`: snapshotted Action type: `command`, `agent_run`,
  `quiesce_environment`, `image_publish`, or `oci_publish`.

The Automation and Action variables are set only while executing an Automation
Action. Command and Agent Automation Run containers receive them, and
`image_publish` supplies them to the Image `.hbr/setup` process. Manual
Environments do not receive Automation or Trigger variables; they receive
`HBR_RUNTIME_SOCKET`, `HBR_RUNTIME_ROOT`, `HBR_ENV_INSTANCE_ID`,
`HBR_ENV_INSTANCE_NAME`, and (for branch checkouts) `HBR_WORKSPACE_REF`.
Configured environment variables and Secrets cannot override Harbor-owned
names. Retries and recovery reuse the originating Run snapshot, so later
configuration edits or removal do not change these values.

New Docker workspace containers use the Environment display handle as both
container hostname and `HOSTNAME`. Action environment variables, Secrets,
Service environment variables, and exec overrides cannot replace it.
Foreground and background execs and SSH pipe or PTY sessions inherit this
identity. Resumed durable containers keep their original hostname and
`HOSTNAME`; Harbor does not recreate durable workspaces to change a hostname.
See [Environment identity](environments.md#instance-display-name-and-hostname).

`oci_publish` does not create a runtime container and does not expose these
variables to repository code. Its identity stays in the Run snapshot, and its
build output is captured directly as Run logs.

Compute the current checkout commit when you need mutable Git state:

```bash
head_commit="$(git rev-parse HEAD)"
```

## `hbr` CLI injection

Harbor injects the `hbr` CLI into every Run Environment, so user Images do not
need `hbr` installed.

Harbor bind-mounts the directory at `/hbr/bin/hbr` and prepends `/hbr/bin` to
`PATH`. Bash also inherits an exported `hbr` function calling `/hbr/bin/hbr`,
covering direct commands, login shells, non-login shells, and interactive
shells even if Image startup scripts overwrite `PATH` or ship a non-executable
`/usr/local/bin/hbr` placeholder. Harbor does not modify Image-owned shell
files or require root access.

The directory mount lets Harbor refresh the injected binary so subsequent
commands and shells use the new executable automatically. Do not replace it
with a file bind or copy the binary into the Image filesystem.

Inside a Run, `hbr` detects the runtime context and focuses help and commands
on Run operations:

```bash
hbr result set --summary "Tests passed"
hbr artifact add dist/app.tar.gz
hbr artifact rm artifact-1a2b3c4d --reason "superseded"
hbr posts comment post-8f3a21bc --body "Started investigation."
hbr events show
hbr run show
```

The CLI uses the same interface whether backed by `hbr serve` or `hbr worker`.

## Runtime channel

Environments negotiate version 2 of the runtime protocol on their
per-Environment Harbor control socket:

```text
/hbr-control/control.sock
```

Control, managed exec, SSH Git, Repository API, and Run reporting share this
single Environment endpoint. The endpoint acts as the Environment's Actor under
its frozen permissions. Access to the socket alone does not prove Run
provenance.

At admission, Harbor issues a random, opaque activation capability for the Run
attempt and passes it to the supervised process in `HBR_RUN_PROVENANCE`. The
injected `hbr` CLI sends it automatically. Harbor binds that capability to the
admitted attempt on the server; request bodies cannot choose a Run or attempt.
Releasing the activation revokes the binding. A background child process holds
provenance only until release, and a retained value cannot bind a later Run.

The injected `hbr` CLI uses the version 2 endpoint as its only runtime socket:

```text
HBR_RUNTIME_SOCKET=/hbr-control/control.sock
HBR_RUNTIME_ROOT=/hbr/run
```

Before calling the endpoint, `hbr` requests `GET /runtime/protocol` and
proceeds only when the server advertises version `2` and an activation
capability is present. Missing, malformed, or version 1 peers fail closed.

The negotiation includes `publicOrigin` and `repositoryName` for display links
such as `hbr branch show --web`. If either is absent, that command returns an
error instead of printing an internal URL. These fields grant no API
credentials and do not change runtime permissions or routing.

The negotiation also returns the Environment's frozen permission snapshot. In
an Environment, `hbr` checks modeled command requirements against that snapshot
to hide unconditionally denied commands from help and return a permission error
on direct invocation. Scope- or target-dependent checks remain `Unknown` and
are enforced by the endpoint on invocation; unmodeled commands also remain
visible and dispatchable. Outside an Environment, `hbr` does not use this
protocol for permission discovery. The runtime socket is the only discovery
channel; HTTP credentials and environment variables do not supply runtime
permissions. Missing or invalid permission data on the runtime channel fails
closed.

The request path is:

```text
run runtime
  -> /hbr-control/control.sock + opaque activation capability (v2)
  -> per-Environment Harbor endpoint
  -> hbr serve API and storage
```

If activation registration or version 2 negotiation fails, execution stops
without falling back to another protocol. `GET /runtime/protocol` advertises
only version `2`.

## Git access

Runs use standard Git over SSH. Harbor configures the checkout with an SSH
remote and an SSH `ProxyCommand` bridging SSH traffic over the runtime socket:

```text
origin=ssh://git@hbr-runtime/<storage-id>.git
ProxyCommand=hbr runtime proxy-ssh
```

Commands such as `git fetch`, `git commit`, and `git push` use stock Git and
stock SSH:

```text
git
  -> ssh
  -> hbr runtime proxy-ssh
  -> CONNECT /runtime/ssh over /hbr/run/hbr.sock
  -> local hbr runtime HTTP proxy
  -> hbr SSH Git handler
  -> repository storage
```

`hbr runtime proxy-ssh` opens an HTTP `CONNECT /runtime/ssh` tunnel on the
runtime socket and copies bytes until the stream closes.

The runtime SSH handler is served internally by Harbor, so `hbr serve` does not
need a public `--ssh-listen-addr` for Run Git access. The container needs
neither direct network access to Harbor nor an upstream Git credential.

## Target Post comments

For a Post-related Event, Harbor sets `HBR_POST_ID`. The injected CLI exposes
the standard `hbr posts` commands scoped to the Run's Repository:

```bash
hbr posts comment post-8f3a21bc --body "Started investigation."
hbr posts comment post-8f3a21bc --body-file -
```

This appends a Message through the runtime socket without public API
credentials or general network access. Harbor attributes the Message to the Run
Identity:

```text
hbr agent: post-agent
```

`hbr post comment` targets `HBR_POST_ID` directly; prefer
`hbr posts comment <post>`.

When a Post-related Run succeeds with `post_result = true`, Harbor appends the
Run result to the target Post. If the primary result Artifact is text or
Markdown, Harbor posts its content; otherwise Harbor posts the result summary
and a reference to the primary Artifact.

## Runtime Post creation

Runs can create Posts in the current Repository over the runtime socket:

```bash
hbr posts add \
  --kind finding \
  --title "Investigate sync retry" \
  --body-file -
```

Create and assign a handoff Post in one command:

```bash
hbr posts add \
  --kind task \
  --title "Implement sync retry" \
  --assign coder \
  --body-file -
```

Inside a Run, `hbr posts add`, `hbr posts comment`, `hbr posts assign`,
`hbr posts link`, `hbr branch status`, `hbr branch open`, `hbr branch update`,
`hbr branch snapshot`, `hbr branch comment`, `hbr branch complete`, and
`hbr branch close` all use the runtime channel.

Inspect the triggering Event with:

```bash
hbr events show
```

With no argument, `hbr events show` uses `HBR_EVENT_ID`. Pass an Event ID to
inspect another Event visible to the Run, and add `--json` for full JSON
output. See [Events](events.md) for output shapes, filters, and streaming.

Create a branch ref, open a Branch post, and assign a worker in one command:

```bash
hbr branch open \
  --name sync-retry \
  --base refs/heads/main \
  --title "Implement sync retry" \
  --assign coder \
  --link resolves:post-8f3a21bc \
  --body-file -
```

From an assigned Branch post workspace, record a review point after pushing
commits, then comment:

```bash
hbr branch snapshot
hbr branch comment \
  --body-file -
```

Use `hbr branch open` to create or adopt the canonical Branch post for
`HBR_WORKSPACE_REF`. Adopting an existing Branch post keeps its recorded branch
metadata. Pass `--link <relation>:<post-ref>` (such as
`--link resolves:post-8f3a21bc`) to connect the Branch post to related Posts.
`hbr branch close` closes the Branch post and deletes the branch ref unless you
pass `--keep-branch`. Repository-scoped read commands (`status`, `show`, `ls`)
and `complete` also use the runtime channel. `complete` closes only the Branch
post and leaves linked Posts untouched. All runtime channel commands stay
scoped to the current Repository.

## Git profile

Harbor configures each Run with a managed Git profile.

The checkout gets repo-local Git configuration:

```ini
[remote "origin"]
  url = ssh://git@hbr-runtime/<storage-id>.git

[core]
  sshCommand = ssh -F /hbr/git/ssh_config
```

Harbor-owned runtime files live outside the checkout:

```text
/hbr/git/ssh_config
/hbr/git/known_hosts
/hbr/git/config
```

The SSH config points Git at the runtime bridge:

```sshconfig
Host hbr-runtime
  User git
  HostName hbr-runtime
  ProxyCommand /hbr/bin/hbr runtime proxy-ssh
  UserKnownHostsFile /hbr/git/known_hosts
```

Authorship belongs to the Run Identity. The Run gets a default Git author for
commits in the checkout and carries the same Identity for `hbr` operations
outside the checkout. See [Git commit identity](../actors.md#git-commit-identity)
for author names and addresses.

Harbor sets `GIT_CONFIG_GLOBAL=/hbr/git/config` for global defaults such as
`safe.directory` on `HBR_WORKSPACE_PATH` and the default Git author outside the
checkout. Environment creation and Image builds materialize the checkout over
the same runtime SSH remote (`ssh://git@hbr-runtime/...` via
`hbr runtime proxy-ssh`). Harbor never copies or bind-mounts the host bare
repository into the container.

## Runtime identity

The Environment socket pins the Actor selected at admission. An opaque,
host-issued activation capability identifies one admitted Run attempt. Code
inside the Environment cannot select another Actor or substitute public
credentials.

The socket carries public Harbor operations, including Runs, Images,
Automations, Policies, and Grants. Every operation checks the same permission
as a normal client, bounded by frozen execution limits and the Actor's current
Grants. A refusal names the Actor, the missing permission, and the checked
resource. Operations without a public permission mapping are refused.

Commands require a specific placement only when they need local host or
container facilities (for example, `hbr serve` on the server host and
`hbr env init` in an Environment). `hbr help --json` reports placement
requirements.

From the bound activation capability, the server derives:

- Run ID.
- Automation ID.
- Repository.
- Ref and commit.
- Git author Identity.
- Runtime permissions.

Environment variables aid discovery but grant no permission. The server accepts
only an active capability it issued for that Environment and rejects missing,
mismatched, forged, or revoked provenance on operations that require it.
Operations without a Run capability are attributed to the Environment Actor
without claiming a producing Run. See
[Policies and Grants](authority-declarations.md) for permission rules.

## Results and Artifacts

Runs can produce a primary result and attached Artifacts.

A result is the primary outcome Harbor displays directly. An Artifact is a
persisted output file linked to the Run.

Agent Automations capture the final assistant message as the Run result and
store it as a primary Artifact named `result.md`.

Command Runs can set results and manage Artifacts explicitly:

```bash
hbr result set --summary "Release package created"
hbr artifact add dist/app.tar.gz --name app.tar.gz
hbr artifact rm artifact-1a2b3c4d --reason "superseded by result.md"
hbr artifact unlink artifact-1a2b3c4d --reason "keep post link"
```

`hbr artifact add` uploads immediately over the runtime socket, links the
Artifact to the current Run (and to a Post when `--post` is given), and prints
its `artifact-...` display ID. Transient socket failures are retried briefly,
then reported as errors. `hbr result set` is collected when the Run exits.

`hbr artifact rm` works only inside the current Run runtime and requires the
full Artifact ID or display ID. Harbor deletes Artifact bytes and metadata only
when every link belongs to the current Run. If the Artifact is also linked to
another subject, use `hbr artifact unlink` to remove only the current Run link.

## Off-host workers

Runs can execute on hosts separate from `hbr serve`:

```text
hbr serve
  owns API, run records, repositories, and durable storage

hbr worker
  claims runs, prepares workspaces, runs runtime environments, and proxies runtime calls

run runtime
  talks only to the worker-local hbr runtime socket
```

The runtime contract stays identical; `hbr worker` forwards runtime requests to
`hbr serve`, keeping Run Images and scripts independent of deployment topology.

## Design constraints

- User-supplied Images do not need `hbr` installed.
- Run Environments do not need direct network access to the public Harbor API.
- The injected `hbr` CLI exposes the standard command interface.
- CLI and Git access share the local runtime channel.
- Logs and Artifacts remain separate concepts.
- Results and Artifacts work identically for command and Agent Automation Runs.
- The runtime interface supports container backends beyond Docker.

## Repository configuration

`hbr config check [path]` and `hbr config fmt [path] [--write]` inspect local
workspace files in an Environment and require no repository-read permission.
`hbr config status` calls the runtime Repository API and requires both the
frozen `repository = self` limit and current `git.read` on that Repository.
Omitting `--repo` uses `HBR_REPOSITORY_ID`; an explicit `--repo` or
`--repository` must match the authenticated Repository by storage ID or
canonical name.

`hbr config status` reports Configuration delivery progress without applying
changes. `hbr config preview` requires current `git.read`, and displaying
permission diagnostics additionally requires `config.authority.preview`. Frozen
execution limits apply to both operations. A denied operation or broken runtime
channel never falls back to public credentials.
