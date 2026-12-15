# The `.hbr` language

Configuration in Harbor is written in `.hbr` files under `.hbr/`.

Harbor supports unversioned `hbr-blocks/v1` and explicit `hbr-blocks/v2`.
`hbr-blocks/v2` makes Repository scoping explicit. Neither profile supports
imports: directories compose Configuration through recursive discovery, and
file or stdin inputs are self-contained.

This reference defines the language: files, blocks, attributes, expressions,
and loading rules. Resource fields live in the resource references:

- [Agents](agents.md): Agent fields.
- [Automations](automations.md): Automation fields, Triggers, Actions, and
  workspace behavior.
- [Environments](environments.md): Environment configuration fields, workload
  Service topology, Scope, Service-volume persistence, and runtime behavior.
- [Conditions](conditions.md): the Condition language for Trigger Event
  matching.
- [Artifacts](artifacts.md): Artifact identity, links, and Artifact retention
  policy.
- [Sync target declaration](automations.md#sync-target-declaration): Sync
  target fields and Mirror commands.
- [Prompt templates](prompt-templates.md): prompt template rendering.

## Files

A `.hbr` file contains declarations:

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  agent coder {
    backend = codex
    prompt  = file("./agents/coder.md")
  }
}
```

Directory input discovers every `.hbr` file recursively in lexical relative
path order within one shared namespace. Splitting Configuration across files
needs no import statements. File and stdin inputs load only the supplied
declarations; neighboring files are ignored. `file()` reads content relative to
the declaring file (or the working directory for stdin) within its permitted
subtree and symlink boundaries. It does not load declarations.

Harbor rejects import statements and import aliases at parse time across
`check`, `preview`, `apply`, `fmt`, local submission, and editor diagnostics.

## Cardinality and repetition

These rules apply to both `hbr-blocks/v1` and `hbr-blocks/v2`, across
directory, file, stdin, check, preview, apply, and editor validation. Editor
checks inspect open buffers only.

Every attribute, map key, and named call argument is an optional or required
singleton and may appear at most once. Put multiple values for a list attribute
in one list. Skill `url` and `source` are mutually exclusive; Action checkout
`ref` and `commit` are mutually exclusive. Block-valued attributes (`action`,
`setup`, `expose`, Service `kind`, `readiness`) follow the same singleton rules
for themselves and their fields.

Child declarations have these cardinalities:

- At file level, `profile` is an optional singleton across the entire tree.
  Anonymous `repo` blocks are repeatable and contribute to one Repository. In
  `hbr-blocks/v1`, top-level `agent`, `skill`, `image`, and `environment` are
  repeatable named resources; `hbr-blocks/v2` places them inside `repo`.
- Inside `repo`, `agent`, `skill`, `image`, `environment`, `automation`,
  `condition`, `concurrency`, `sync`, `artifact_retention`, and `run_retention`
  are repeatable named resources. Each kind has a repository-wide handle
  namespace across all `repo` blocks and files. `authority` is an optional
  singleton across those blocks and files (`hbr-blocks/v2` only).
- Inside `authority`, `policy` and `grant` are repeatable named collections,
  each with its own namespace. Policy `rule` children are repeatable positive
  alternatives. Grant `rule` children repeat to narrow permissions; `recipient`
  is a required singleton. Rules are anonymous, need no unique handle, and
  declaration order does not set priority.
- Inside `image`, `checkout` is an optional singleton.
- Inside `environment`, `service` and `retention` are repeatable named
  collections with handles unique per kind within that Environment
  configuration. Service dependency order comes from `depends_on`, not
  declaration order. Named and inline Environment configurations reject `setup`
  and `prebuild`; put setup on an Image and publish it with an `image_publish`
  Automation.
- Inside `service`, `volume` is a repeatable named collection with handles
  unique within that Service. Separate Services can reuse a volume handle.
- Inside `automation`, `trigger` is repeatable (OR across Triggers, AND within
  a Trigger). Multiple matching Triggers start at most one initial Run per
  Event. An Automation without Triggers runs only manually. `schedule` and
  inline `concurrency` are optional singletons. A `concurrency` reference
  attribute and an inline concurrency value select the same singleton and
  cannot coexist. `action` is a required singleton attribute.
- Inside a runtime Action (`command` or `agent_run`), inline `environment` and
  `checkout` are optional singletons. An `environment` reference attribute and
  an inline Environment value select the same singleton and cannot coexist;
  runtime Actions require exactly one of them. `image_publish` and
  `config_apply` accept an optional singleton `checkout`. `oci_publish` accepts
  an optional singleton `retention`. Other Action kinds accept no child blocks.
- Inside `sync`, `trigger` is an optional singleton (manual when omitted).
  `refspec` is repeatable and requires at least one block. Refspecs accumulate
  in source order.
- Inside Environment `retention`, `artifact_retention`, and `run_retention`,
  `match` is an optional singleton whose predicates combine with AND. Retention
  rules preserve declaration order across files loaded in lexical relative path
  order.

All other child bodies are leaves accepting attributes or pattern Conditions
without child collections. Repeated Conditions stay separate AND predicates,
even on the same path. Triggers, refspecs, and retention rules preserve source
order. Service topology compilation canonicalizes Services and volumes by ID;
source order does not set priority. Collections accumulate without last-wins
replacement. Named resources with external names require unique external names
within their kind.

Duplicate declarations fail validation and report both the repeated declaration
and the original file, line, and column. Combine list or map values into one
attribute, choose one of an inline value or named reference, and keep each
singleton block (including `authority`) in one declaration.

## Profile and repository scope

An unversioned tree uses `hbr-blocks/v1`: `agent`, `skill`, `image`, and
`environment` live at top level, while `automation`, `sync`, `condition`,
`concurrency`, `artifact_retention`, and `run_retention` live in anonymous
`repo {}` blocks.

Select `hbr-blocks/v2` for the entire input by placing one `profile` block in a
supplied file or any discovered `.hbr` file:

```hbr
profile { version = "hbr-blocks/v2" }

repo {
  agent coder { backend = codex }
  image go { source = "golang:1.25" }
  environment build { image = go }
}
```

In `hbr-blocks/v2`, all repository-scoped declarations belong inside `repo {}`:
Agent, skill, Image, Environment configuration, Automation, Sync target,
Condition, concurrency, and retention. Anonymous `repo {}` blocks target the
current Repository. A named `repo product { repository_id = "<stable-id>" ... }`
block selects a specific Repository. An externally authorized source can
install a target-local Agent, Image, Environment configuration, and Automation
graph with source-owned concurrency in another Repository. Configuration
management and the target's Repository grant must both be established
externally; the declaration grants neither.

Policies can be top-level with explicit targets or repository-scoped with
Repository defaults. Grants can be named or anonymous with an inline Policy and
live inside their recipient Repository. See
[Policies and Grants](authority-declarations.md).
Host scopes are unsupported. `check`, `preview`, and `apply` use the same
profile.

When moving a tree from `hbr-blocks/v1` to `hbr-blocks/v2`, keep existing
declaration bindings intact and update relative `file()` paths if declarations
change files. `config apply` rejects a profile switch that would delete an
existing file-managed resource, because identity preservation cannot be
verified. `hbr config fmt` formats syntax only and does not change profiles or
move declarations.

Local Automation submission supports directories, files, and stdin:

```sh
hbr auto add test --config ./experiment --repo my-repo
hbr auto run --config ./experiment --execution-binding test --repo my-repo --ref refs/heads/main
hbr auto run --config - --execution-binding test --repo my-repo --ref refs/heads/main
```

The input must include the Automation and all supporting declarations. Snapshot
execution requires an exact match to the selected approved Automation. Local
submission does not reconcile file-managed Repository Configuration.

Declaration order does not affect reference visibility: a resource can
reference another declared later in the same file or in another loaded file.
Lexical file order ensures deterministic diagnostics and formatting.

## Comments

Comments begin with `#` and run to the end of the line:

```hbr
# Runs after main updates.
trigger on repo_push {
  ref.name == "refs/heads/main" # exact ref match
}
```

`hbr config fmt` preserves leading and inline comments.

## Statements

Block bodies contain statements of four forms:

- **Attribute**: `name = expression` assigns a property of the resource.
- **Block**: `kind { ... }` or `kind name { ... }` declares a resource or
  nested part. Trigger and Condition blocks declare a subject type with `on`:
  `trigger on repo_push { ... }`, `condition mine on post_assigned { ... }`.
- **Predicate**: `path operator value` tests a field of the declared subject,
  such as `assignee.identity == automation.agent.identity`.
- **Reference**: a bare identifier naming a shared definition, such as a named
  Condition.

`=` configures the resource; predicate operators (`==`, `!=`, `in`, `not in`,
`contains`, `not contains`, `exists`, `absent`) test the matched subject.
Predicates and references are valid only in pattern contexts (`trigger`,
`condition`, and retention `match` bodies). The `starts_with` operator is
available only in `trigger` and `condition` bodies; see
[Conditions](conditions.md).

Whitespace is insignificant. After a dotted identifier, the next token decides
the statement form (`=` for attributes, an operator for predicates, `{` for
blocks, anything else ends a bare reference). `hbr config fmt` places one
statement per line.

Two rules keep the grammar unambiguous:

- Operator words and `on` (`in`, `not`, `contains`, `exists`, `absent`, `on`)
  are reserved and cannot be used as identifiers.
- Labeled blocks appear only in definition contexts, and bare references appear
  only in pattern contexts.

## Blocks

Blocks declare resources or nested parts. Complete `hbr-blocks/v2` example:

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  agent coder {
    backend           = codex
  }
}
```

The first identifier is the block kind; the second, when present, is the local
binding name:

```text
agent coder { ... }
kind  binding
```

Trigger and Condition blocks include an `on` clause after the binding name:

```text
trigger on repo_push { ... }
condition assigned_to_my_agent on post_assigned { ... }
```

Inside an Automation, a Trigger with no body can omit braces:

```hbr
trigger on repo_push
```

Anonymous blocks inherit meaning from their parent:

```hbr
repo {
  automation test_main { ... }
}
```

Inside `.hbr/`, anonymous `repo {}` targets the current Repository.

## Identifiers and names

Bindings use identifiers:

```text
identifier = letter { letter | digit | "_" }
```

Named declarations use their binding (config handle) as the default external
Harbor name. This applies to Agents, Automations, Images, named Environment
configurations, Sync targets, and nested Services. Spelling is preserved verbatim
(`test_main` stays `test_main`).

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image container_image { source = "golang:1.25" }
  environment go {
    image = container_image
  }
  automation test_main {
    action = command {
      environment = go
      command = ["go", "test", "./..."]
    }
  }
}
```

Inspect this Automation with `hbr auto show test_main`. References inside
`.hbr` always use declaration bindings.

Set optional `name` to use a different external Harbor name (including
characters identifiers cannot contain) while keeping the handle stable:

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image container_image { source = "golang:1.25" }
  environment go {
    image = container_image
  }
  automation test_main {
    name = "test-main"
    action = command {
      environment = go
      command = ["go", "test", "./..."]
    }
  }
}
```

Inspect this Automation with `hbr auto show test-main`. Matching resources
created by command follow [Configuration ownership](../configuration.md#ownership).
File-managed identity stays attached to the persisted declaration binding.
Editing or removing `name` renames that same resource (removing `name` restores
the binding). Changing a persisted binding does not rename the resource in
place: a new binding creates a replacement and deletes the old resource, or
causes a name conflict. Preview and resolve those changes before applying.
Nested Services also have explicit stable `id` values for topology identity;
see [Environments](environments.md#workload-service-topology).

Automations take a typed `scope` naming the Trigger subject (`event` by
default, or `automation`, `post`, `artifact`, `branch`, `run`, `agent_thread`,
`repository`). Every Trigger on the Automation must provide that subject.

Example fragment inside a `hbr-blocks/v2` `repo {}` block (assuming `coder`
and `ubuntu` are declared):

```hbr
automation respond_to_post {
  scope = post

  schedule {
    delay = 5s
  }

  trigger on post_assigned
  action = agent_run { agent = coder environment = ubuntu }
}
```

`schedule.delay` sets the scheduling delay.

## Attributes

Attributes use `name = expression`:

```hbr
enabled = true
timeout = 10m
command = ["go", "test", "./..."]
```

A command Action accepts `script = file("./scripts/test.sh")` instead of
`command`. Harbor reads the file from Configuration and runs its captured
content with `/bin/sh`, independent of the Run's checkout. The path is relative
to the declaring file and must stay within its directory.

Resource references use bare identifiers:

```hbr
agent = coder
```

## Expressions

Supported expression forms:

```hbr
"string"
3
10m
true
false
coder
["go", "test", "./..."]
{ CGO_ENABLED = "0" }
file("./agents/coder.md")
command {
  environment = environment {
    image = go
  }
  command     = ["go", "test", "./..."]
}
agent_run {
  agent       = coder
  environment = ubuntu
  post_result = true
}
quiesce_environment {
  environment = tug_runtime
  timeout     = 1m
}
retention {}
```

There is no implicit type conversion. `"2"` is a string, not an integer, and
resource references are bare identifiers, not strings.

Bare identifiers follow the field's schema: a resource reference in one field,
or an enum value in another. Quote only actual strings such as external names,
URLs, and Git refs.

Nested blocks hold structured settings, such as Triggers inside an Automation:

```hbr
trigger on repo_push {
  ref.name == "refs/heads/main"
}

trigger on post_assigned {
  assignee.identity == automation.agent.identity
}
```

### Inline selection syntax and cutoff

In both `hbr-blocks/v1` and `hbr-blocks/v2`, Environment and concurrency
selections are attribute values:

- Action Environment: `environment = shared` or
  `environment = environment { image = go }` in `command` and `agent_run`.
- Automation concurrency: `concurrency = shared` or
  `concurrency = concurrency { limit = 1 }`.

Named declarations (`environment shared { ... }` and
`concurrency shared { ... }`) keep block placement. Triggers, schedules,
checkout, Services, volumes, and retention remain child blocks. Harbor rejects
bare child blocks `environment { ... }` inside Actions and
`concurrency { ... }` inside Automations across `check`, `preview`, `apply`,
`fmt`, local submission, and editor diagnostics.

`command` and `agent_run` Actions accept either one named reference
(`environment = shared`) or one inline value
(`environment = environment { ... }`), never both. Inline blocks support the
complete Environment configuration schema: Image, exposure, Services, volumes,
Secrets, and retention. Lifecycle and selection follow the resolved Scope, with
optional `environment_scope` override on the Action.

Control-plane Actions take no inline Environment:

- `quiesce_environment` accepts one named persistent Environment configuration
  reference.
- `image_publish` accepts no Environment.
- `oci_publish` accepts no Environment, environment variables, Secrets, or
  registry settings. Optional string fields are `dockerfile` (default
  `Dockerfile`), `context` (default `.`), and `platform` (default daemon
  native). Optional `tags` is a list of Docker tag templates, each requiring an
  explicit tag; the `hbr.local` namespace is reserved for Harbor's canonical
  tag. Optional `timeout` bounds source extraction and the Docker build.
  Dockerfile and context paths are repository-relative and cannot escape the
  source tree. An optional `checkout` block pins a ref or commit. See
  [Automations](../automations.md) and
  [Published container images](oci-publications.md).

`oci_publish` snapshots its fields and resolves the source commit before
enqueueing. Runs for one Repository serialize their Docker build step, in
addition to configured Automation concurrency rules. Cancellation stops the
active Git archive, tar extraction, or Docker build. Log persistence is
required for success; a log write failure fails the attempt. Successful builds
receive an `hbr.local/...` reference owned by Harbor and store
`localReference`, `aliases`, `configDigest` (the Docker image ID), `platform`,
and `sourceCommit` in Run result metadata. Resolved tags are stored in the Run
payload before enqueue, so retries do not rerender changed refs or
Configuration. The local image lives in the configured Docker daemon outside
Run Artifact retention; Operators manage daemon capacity and prune unused
`hbr.local/` images.

`oci_publish` requires the Operator to set
`HBR_MANAGED_DOCKER_PRIVILEGED=true` on the server. Harbor connects to
`DOCKER_HOST` when set and otherwise `unix:///var/run/docker.sock`. Docker
daemon access is privileged: enable `oci_publish` only on a trusted Harbor
server and grant access only to the selected Unix socket or an authenticated,
protected remote endpoint. Never expose an unauthenticated TCP daemon. Before
extracting source, Harbor runs `docker version` against the daemon and reports
connectivity or permission failures with the endpoint name. Local image stores
belong to one daemon, so changing `DOCKER_HOST` changes where `hbr.local/`
references resolve.

An inline Environment configuration is persisted and visible to Operators. Its
identity is the owning Automation resource ID plus `action.environment`; its
derived name updates when the Automation is renamed. Converting between named
and inline, deleting and recreating the Automation, or moving its structural
path creates a new identity. Persistent keys are unique within a Repository and
collisions fail closed.

Set `post_result = true` on `agent_run` to append the final successful Run
result to the target Post. The default `false` keeps the result on the Run;
Agents reply to Posts explicitly with `hbr posts comment`.

## Strings

Strings use double quotes:

```hbr
description = "Run tests on main"
```

Supported escapes: `\"`, `\\`, `\n`, and `\t`.

## Numbers and durations

Numbers begin with a digit. Duration fields accept suffixes such as `s`, `m`,
and `h`:

```hbr
max_attempts = 3
timeout      = 10m
```

## Lists and maps

Lists are ordered:

```hbr
command = ["go", "test", "./..."]
```

Maps use braces:

```hbr
env = {
  CGO_ENABLED = "0"
  GOFLAGS     = "-count=1"
}
```

Map keys can be identifiers or quoted strings:

```hbr
files = {
  "/workspace/ci/test.sh" = file("./ci/test.sh")
}
```

## File sources

`file("path")` reads a Repository file relative to the declaring `.hbr` file:

```hbr
prompt = file("./agents/coder.md")
```

`.hbr` files cannot read host environment variables. Reference Harbor Secrets
where a runtime needs credentials.

## Formatting and validation

Validate, format, preview, and inspect Configuration with `hbr config`:

```bash
hbr config check .hbr
hbr config fmt .hbr --write
hbr config preview .hbr
hbr config status
```

- `check` validates syntax, cardinality, and resource rules.
- `fmt` applies canonical formatting.
- `preview [path]` takes a directory, uploads a bounded read-only snapshot (max
  8 MiB, no symlinks), and compares it against current Repository state.
  `preview .` selects `.hbr` from a Repository root. `preview --ref <ref>` and
  `preview --commit <oid>` compile Git content already on the server.
- `status` shows the last Configuration apply attempt.

`hbr auto` reads the same `.hbr` syntax for single-Automation CLI workflows:

```bash
hbr auto add post-responder --config .hbr/automations/post-responder.hbr
hbr auto run --config .hbr/automations/post-responder.hbr --execution-binding post-responder --ref refs/heads/main
```

`hbr auto add --config` creates or updates a durable CLI-managed Automation.
`hbr auto run --config` starts one Run from an exact snapshot matching an
approved Automation without modifying durable definitions.

## Resource blocks

In `hbr-blocks/v2`, resource blocks inside `repo {}` declare file-managed
Repository resources (this example requires `agents/coder.md` beside the
declaring file):

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image container_image { source = "hbr-automation:local" }
  agent coder {
    backend = codex
    prompt  = file("./agents/coder.md")
  }

  environment assigned_tug_post {
    image = container_image

    service docker {
      id = "docker"
      kind = docker {
        mode    = privileged
        storage = "30GiB"
      }
    }
  }
}
```

Add an Automation using those resources (requires `prompts/post.md` beside its
declaring file):

```hbr
repo {
  automation post_agent {
    action = agent_run {
      agent           = coder
      environment     = assigned_tug_post
      prompt_template = file("./prompts/post.md")
    }
  }
}
```

An Action's `environment` selects a declared Environment configuration.
Environment configurations supply the runtime Image and runtime or workspace
defaults. Optional `environment_scope` overrides the Automation Scope for that
binding (`event`, `automation`, `repository`, `branch`, or `post`); every
Trigger must provide that subject.

Harbor rejects `host_docker`; declare a managed `docker` Service instead.
Harbor never supplies the host Docker socket or its group to an Environment. A
managed Docker Service owns its daemon, storage, child resources, and private
socket within the Environment lifecycle. Privileged mode requires explicit
Operator authorization and is appropriate only for trusted Environments.

An `environment` block can declare network exposure with `expose = <provider> { ... }`.
Keys map listeners to container ports: `https = <port>` for the root HTTPS
Endpoint and `"tcp:<n>" = <port>` for a raw TCP forward. Quote keys containing
non-identifier characters such as `"tcp:5432"`:

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image container_image { source = "golang:1.26" }
  environment dev {
    image = container_image

    expose = tailscale {
      hostname = "{{ .Repository.Name }}-{{ .Instance.ShortID }}"

      https      = 8080
      "tcp:5432" = 5432
    }
  }
}
```

The provider kind references a host-configured Exposure Provider without
exposing its credentials. See [Exposure](environments.md#exposure) for Endpoint
behavior.

An `environment` block can also declare named `service` blocks. Service
`depends_on` references those bindings, while each Service carries an explicit
stable `id` that survives binding and name changes. See
[Workload Service topology](environments.md#workload-service-topology).

An [inbound source](../events.md#receive-a-build-report) uses its binding as the URL name. The `inbound` block requires `sender`, a Service account UUID. The optional Boolean `enabled` defaults to `true`.

## Declaration handles and external selectors

References to declared resources are bare handles with exact spelling and case.
Lookup checks only the expected resource kind across all loaded files,
regardless of declaration order. An external `name` is never an alias. Each
kind has its own handle namespace, so an Image and an Environment configuration
can share a handle.

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image go { source = "golang:1.25" }
  environment test_runtime { name = "testing" image = go }
  automation test {
    action = command { environment = test_runtime command = ["go", "test", "./..."] }
  }
}
```

Here `environment = testing` fails unless an Environment configuration with
handle `testing` exists, and `environment = "testing"` always fails. Renaming
`name` leaves the reference bound to `test_runtime`.

Declared-reference fields:

- Environment `image` (named or inline) and `image_publish.image`: Image
  handles.
- Action `environment`: Environment handle or
  `environment = environment { ... }`.
- `agent_run.agent`: Agent handle.
- Agent `skills` and `selected_skills`: lists of skill handles, including the
  built-in `hbr` skill.
- Automation `concurrency`: concurrency handle or
  `concurrency = concurrency { ... }`.
- Named Conditions in Trigger and Condition bodies: Condition handles.
- Service `depends_on`: Service handles within the containing Environment
  configuration (resolved to stable Service IDs).

Strings and external selectors have separate rules:

- Image `source` and Service `image` are container image strings.
- Sync `credential`, Action `secrets`, and Service `secrets` select Secrets
  (`repo:<name>`, `host:<name>`, or a bare Repository name) as strings or
  identifiers.
- Checkout `ref` and `commit` are strings or supported Event selectors.
- Names, paths, commands, prompts, URLs, tags, environment maps, and predicate
  values are schema-defined literals.
- Backend, Scope, retention action and order, Docker mode, volume persistence,
  and other enums use bare enum identifiers.
- Permission IDs, recipients, Policy includes, and targets are pinned or
  external selectors governed by the permission declaration schema, never
  implicit local handle lookups.

Harbor rejects quoted resource references and external-name aliases in `check`,
`preview`, `apply`, and local submission. Declare an Image with
`source = "container:tag"` and reference its bare handle from `environment.image`;
define Image setup on the Image and publish it with `image_publish`. Adoption
follows [Configuration ownership](../configuration.md#ownership). Changing a
declaration handle does not preserve resource identity; preview before
applying.

Directory discovery, standalone files, and stdin share the same compiler;
standalone inputs must include all referenced declarations. Local Automation
submission resolves handles and translates selected Image names to full
Repository Image IDs before sending API requests. CLI Automation selection
arguments remain CLI selectors, not `.hbr` expressions.

Editor diagnostics apply the same typed handle rules across open buffers and
offer exact handles in completion. Missing namespaces in partial open buffers
are deferred until full `check`, `preview`, or `apply`; wrong-type handles in
open buffers are diagnosed immediately.

Already persisted Automations, Environment configurations, and queued Run
snapshots continue executing without recompiling `.hbr` source; submitting
Configuration anew always validates against these rules.
