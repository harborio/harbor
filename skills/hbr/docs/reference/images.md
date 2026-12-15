# Images

An Image defines the starting state for an Environment: a container source, a
checkout path, and an optional setup script. An Image revision is an immutable,
prepared build of an Image that speeds up new Environment starts.

## CLI and API creation

Create a CLI-managed Image:

```bash
hbr images add go --source golang:1.25 \
  --checkout-path '/workspaces/{{ .Name }}' --user 1000 \
  --setup-file ./setup
```

Only the name and `--source` are required. The command prints the Image name to
stdout, or the full Image record with `--json`. Creation does not pull the
source image, run setup, or publish an Image revision. Omitting
`--checkout-path` defaults to `/workspace`. `--setup-file` reads a local script
with a valid shebang and stores its content and SHA-256 digest.

`POST /api/v1/repos/<repo>/images` accepts `name`, `source`, and optional
`checkoutPath`, `user`, and `setup` (script content, not a server file path).
It returns `201` with `{ "image": <Image> }`. Duplicate names (including
file-managed Images) return `409`; invalid inputs return `400`. Creation never
updates an existing Image. Edit file-managed Images in their `.hbr`
Configuration.

## Updating and removing CLI-managed Images

Update an existing CLI-managed Image in place:

```bash
hbr images update dev --source registry.example/dev:new
hbr images show dev
```

Updating preserves the Image ID, name, creation time, ownership, and immutable
Image revision history. Only supplied fields change:

- `--source`: replaces the container source (cannot be empty).
- `--checkout-path`: replaces the checkout path; an empty value restores
  `/workspace`.
- `--user`: replaces the runtime user; an empty value restores the source
  image's default user.
- `--setup-file`: replaces the setup script from a local file with a shebang;
  an empty file clears setup.
- `--clear-setup`: clears setup (cannot be combined with `--setup-file`).

Updating does not pull, build, run setup, or publish an Image revision. New
Environments resolve the updated source before picking a compatible Image
revision; a different source identity never reuses an incompatible revision.
Existing Environments keep their recorded image and writable state, and
resuming an Environment does not apply the update. Queued Runs keep their
frozen Image snapshot.

`POST /api/v1/repos/<repo>/images/<image>` accepts optional `source`,
`checkoutPath`, `user`, and `setup` fields and returns `200` with
`{ "image": <Image> }`. Omitted or `null` fields stay unchanged; `setup: ""`
clears setup. Supply at least one non-null field. Invalid updates return `400`,
missing Images return `404`, and file-managed conflicts return `409` naming the
owning `.hbr` declaration. Name and ownership cannot be changed here.

You can remove an unused CLI-managed Image and recreate it (which allocates a
new Image ID and defaults):

```bash
hbr images rm dev
hbr images add dev --source registry.example/dev:new
```

Prefer `hbr images update` when modifying an existing Image. `hbr images rm`
(alias `remove`) fails with `409` naming the first blocker if the Image is
referenced by:

- any retained Image revision, including the newest published revision;
- an Environment configuration, including a retired inline configuration;
- an Automation Image binding;
- a retained Run or scheduled Automation evaluation;
- a non-deleted Environment, including stopped and failed Environments.

There is no force or cascade option. Removal never deletes Docker images, Image
revisions, Runs, or Environments. Deleted Environment audit records keep their
recorded identifiers. Because retention protects the newest Image revision,
update or keep an Image that has published history rather than removing it.

`DELETE /api/v1/repos/<repo>/images/<image>` returns `200` with
`{ "removed": true, "image": <removed Image> }`, `404` when missing, and `503`
if the Environment store is unavailable. Edit or remove file-managed Images in
their `.hbr` Configuration.

Update and remove print nothing on success unless `--json` is set. Selectors
accept names, source keys, full IDs, and unambiguous raw or `image-` ID
prefixes; ambiguous selectors fail without changes. Repository selection uses
checkout context or `--repo` / `--repository`.

## Definition

Inside `repo {}` in `.hbr` Configuration, `image <binding>` accepts:

- `name`: optional external name; defaults to the binding. Setting `name` keeps
  the stable configuration handle. See
  [identifiers and names](hbr-blocks.md#identifiers-and-names) for rename
  limits.
- `source`: required external container image reference.
- `user`: optional existing account name, numeric UID, or `user:group`.
- `checkout`: optional block with an absolute, non-root `path` or path
  template.
- `setup`: optional setup script, either `file("./path")` content with a
  shebang or an argv list referencing an executable in the workspace.

An Environment configuration references an Image by binding in its `image`
field.

## Runtime user

Declare an explicit runtime user inside `repo {}`:

```hbr
image universal {
  source = "mcr.microsoft.com/devcontainers/universal:linux"
  user = "codespace"
  setup = file("./setup")
  checkout { path = "/workspaces/{{ .Name }}" }
}
```

Omitting `user` keeps the source image's default Docker user and environment.
Explicit values accept an account name or numeric UID, optionally followed by a
group name or numeric GID (`codespace`, `1000`, `codespace:1000`,
`1000:1000`). Numeric IDs must be between `0` and `2147483647`. Names must
start with a letter or `_` and contain letters, digits, `_`, `.`, or `-`, with
an optional trailing `$`. Surrounding whitespace is trimmed, and an empty value
behaves as omitted.

The selected UID must have an entry in the source image's `/etc/passwd`, an
existing writable home directory, and an executable absolute shell. Docker
resolves the requested group. Missing or invalid accounts fail before checkout
or setup; Harbor never creates accounts or falls back to root. The source image
must include `/bin/sh`, `id`, `awk`, `git`, and an SSH client. Harbor does not
interpret devcontainer configurations, Features, or lifecycle commands.

Harbor resolves the source to an immutable Docker config ID, inspects the
account in that pinned image, and captures a configuration-only image with the
selected user and its passwd-derived `HOME`, `USER`, `LOGNAME`, and `SHELL`.
The source image's remaining environment and filesystem stay intact. This step
does not run setup, create a privileged container, or mount host sockets.

Checkout, setup, publication, Automation commands and Agents, direct and
background exec, and interactive or SSH sessions inherit that image identity.
Files written by those processes belong to the selected UID and GID.

For explicit users, the compatibility identity is
`docker-user-v2:<recipe-hash>`, derived from the pinned upstream config ID and
normalized user selection (excluding capture timestamps). Environments still
record an immutable Docker config ID for execution.

Harbor's retention collector removes unused dangling user-source captures
labeled `io.hbr.managed=true` and `io.hbr.kind=user-source` once they are older
than 24 hours. Docker protects captures referenced by running or stopped
containers and child Image revisions. Existing Environments retain their
recorded image and filesystem after `user` changes; new Environments use the
new selection. Queued Runs snapshot the Image, and published Image revisions
record the selected user.

## Checkout paths

Declare a custom checkout path inside an Image:

```hbr
checkout {
  path = "/workspaces/{{ .Name }}"
}
```

`.Name` is the Repository directory name (the final path component) with one
trailing `.git` removed: `hbr.git` becomes `hbr`, and `team/demo.git` becomes
`demo`. Empty names, `.`, `..`, whitespace, control characters, `/`, `\`, and
braces are rejected. Only `{{ .Name }}` is allowed; functions, other fields,
conditionals, variables, and template definitions are rejected.

Configuration checks validate syntax; publication and Environment creation
render the template in Repository context and require a clean absolute non-root
path without control characters, braces, backslashes, or traversal components.
Literal custom paths (including `/workspace`) are supported. Omitting
`checkout` or `path` defaults to `/workspace`.

Images retain the authored template, while published Image revisions and
Environments record concrete paths. Existing Environments stay at their
recorded path after Configuration changes or Repository renames. A new path
cannot select an Image revision prepared for a different path.

Setup and command processes receive `HBR_WORKSPACE_PATH`, and Agent prompt
templates receive `.Workspace.Path` (including the recorded path when reusing
an Environment). Use these values or the working directory rather than
hardcoding `/workspace`. Dockerfile `WORKDIR` does not control the checkout
location.

## Publication

`image_publish` is an Automation Action that prepares and publishes an Image
revision. It references an Image, accepts optional Action Secrets, and declares
a `checkout` with either `ref` or `commit`. Standard Triggers, Conditions,
retries, cancellation, and Run logs apply. Publications for the same Repository
Image serialize on one concurrency key.

This complete Configuration publishes a Go Image after pushes to `main`:

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image go {
    source = "golang:1.25"
    checkout { path = "/workspaces/{{ .Name }}" }
  }

  automation publish_go {
    action = image_publish {
      image = go
      checkout { ref = "refs/heads/main" }
    }
    trigger on repo_push { ref.name == "refs/heads/main" }
  }
}
```

After applying the Configuration, you can also run publication manually:

```bash
hbr automations run publish_go --ref main --follow
```

During publication, setup receives `HBR_AUTOMATION_NAME`,
`HBR_ACTION_NAME=action`, and `HBR_ACTION_TYPE=image_publish` from the Run's
immutable Automation snapshot. Configured Action environment cannot override
them, and they are absent when setup runs during manual Environment creation.
See [Inside a Run](run-runtime.md) for the full variable contract.

Checkout selection rules:

- `checkout { commit = event.transition.after.commit_oid }` uses the commit
  from a Git Event's transition.
- `checkout { commit = event.commit }` uses the Event's commit where available
  (fails if the Event has no commit).
- A literal commit selects that exact commit.
- `checkout { ref = "..." }` resolves the ref tip when Harbor creates the Run.

Publication resolves the source and checkout once, starts clean, runs setup,
and publishes atomically. Failed or canceled Runs create no Image revision.
Runtime Git, control, and ephemeral Secret channels are excluded from the
captured layer.

### Publication permissions

Image publication runs as the Automation's `<automation-id>:action` Identity
with Repository Scope. It does not select an Agent or capture an Agent Policy.

Admission, preparation attempts, and manual retries require live `git.read` on
the owning Repository, with recipient restrictions permitting the publication
Actor. Evaluation checks the full permission chain, including source trust,
Policy reductions, expiry, default suppression, and parent revocation. Only
that same-Repository read is granted to the publication caller; ordinary Actor
or Agent Grants cannot widen it, and publication creates no durable Grants.

The publication runtime restricts Git to read-only access on the owning
Repository at the Run's pinned commit, even if its branch advances. Setup can
read the owning Repository, but cannot write Git refs or read other
Repositories. Each SSH read and streaming renewal rechecks live permissions.
Revocation blocks further reads without undoing completed checkouts or
terminating arbitrary setup commands.

Each attempt reconstructs its permission binding from the stored Run's type,
Automation ID, Repository, and canonical Actor, rather than storing effective
permissions in the Run payload. Failed publication Runs can be retried under
current permissions while preserving their stored Image and Automation
snapshots and source commit. An unbound Actor, mismatched Identity, or
conflicting Automation snapshot fails closed.

## Revision provenance and compatibility

Each Image revision records Image identity, source digest, publication ref and
resolved commit, selected user, checkout path, setup form and digest or argv,
setup contract, producing Automation and Run, Secret identifiers and versions
(never values), trust domain, backend and snapshot versions, provider and
content identity, timestamps, and physical size evidence.

Each preparation gets a unique provider revision identity derived from its
setup configuration and concrete checkout path, so republishing at the same
commit never overwrites an earlier tag. Image revision records are immutable:
repeating an identical metadata write is idempotent, while rewriting an
existing provider reference with different evidence fails.

Before selecting an Image revision for any new Environment, Harbor resolves the
source on the execution Docker daemon. Resolution is local-first: Harbor uses
an existing local image without pulling, and pulls and inspects if absent.
Daemon errors, failed pulls, and missing identities fail start or publication
rather than allowing an unverified cache hit. This applies to
Automation-created Environments, raw sources with empty setup, and
`image_publish`.

Without an explicit user, the source identity is
`docker-config:sha256:<config-id>`, including locally built images without
registry `RepoDigests`. Harbor pins the resolved config ID through container
creation and publication so retagging mid-run cannot mix sources. Images keep
their authored source reference for inspection.

Source freshness is local to the Docker daemon. Remote tag updates appear only
after an Operator pulls or refreshes the source on that daemon. Local tag
updates from `oci_publish` are detected automatically, though an unchanged tag
cannot reveal a failed publisher. Resuming an existing Environment keeps its
writable state without refreshing or rebuilding.

An Image revision is compatible when selected user, source identity, Repository
and checkout isolation, trust domain, backend, snapshot format, and setup
configuration match. Publication ref, checkout commit, Automation name, and
invocation identity do not restrict reuse.

Setup uses two capture contracts:

- `setup = file("./setup")` captures the file contents when Configuration is
  loaded. Changing that content invalidates prepared Image revisions. It
  captures only that file, not Repository scripts it calls, so unchanged
  captured content can reuse prepared revisions across commits even when
  delegated scripts change.
- `setup = ["./setup", "argument"]` captures the ordered command and arguments.
  Changing argv invalidates prepared revisions; editing the script in the
  Repository without changing argv does not.

Adding or removing setup, or switching between forms, invalidates prepared
revisions.

Every new Environment reconciles the requested checkout and runs setup from its
frozen Image definition, even after an Image revision cache hit. Revision-saved
setup is provenance and does not replace the selected Image's setup. Setup must
succeed before admission. When no compatible revision exists, Harbor starts
from the resolved source and runs setup; `image_publish` is not required.

Write setup scripts to reconcile stale state rather than only tolerating
repetition: remove obsolete dependencies and handle version changes in either
direction when switching branches. Existing persistent Environments keep their
writable state and resume behavior.

Deleting a live Environment never deletes shared Image revisions, and
referenced revisions prevent deletion of their Image.

Repository retention protects the newest published Image revision for each
Image and every revision referenced by non-deleted Environments (running or
stopped), by either provider image reference or content digest. Preview and Run
results report the dependency count and an example Environment. Once references
are removed, superseded revisions become eligible after the one-hour
publication grace period and ownership checks. References created after
planning block execution and report failures rather than claiming removal.
Harbor-owned dangling image pruning reports provider-confirmed reclamation
separately.

Manual Environment starts (including `hbr env start --image=<image>`) use the
same compatibility selection, preferring published revisions and falling back
to the resolved immutable source ID.

## CLI inspection

`hbr images ls` prints aligned `NAME`, `SOURCE`, `CHECKOUT`, and `SETUP`
columns, showing `-` for missing values and truncating long values. Run
`hbr images ls --json` for the complete `images` collection (full source
references, user selection, setup content or argv, IDs, and timestamps) with no
table text.

`hbr images show <image>` prints an Image and its Image revisions. Both
commands use the current checkout's Repository by default; pass `--repo <name>`
or `--repository <name>` to select another Repository. `image` is an alias for
`images`.

The `CHECKOUT` column and `Checkout` field resolve templates using the selected
Repository's canonical name: an Image in `hbr.git` with
`/workspaces/{{ .Name }}` displays `/workspaces/hbr`. Literal paths stay
literal, and omitted paths display `/workspace`. Invalid paths fail before any
table or detail output is printed.

The list and show API envelopes include `repositoryName` (the canonical
Repository name, even when queried by storage ID). Image `CheckoutPath` fields
keep their authored values in API and `ls --json` output, and revision paths
keep their recorded values. Inspection never mutates Images, revisions, or
Environments.

## Revision identity encoding

Image revision identities use ordered JSON fields, omit empty publication or
setup identities and checkout paths, distinguish `null` from empty setup
arrays, and encode the first 16 bytes of the SHA-256 digest as lowercase hex.
