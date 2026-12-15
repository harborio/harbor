# Artifacts

An Artifact is a persisted Repository-local file that Harbor stores, displays,
and links to Runs, Posts, or other resources. [Runs](runs.md) often produce
Artifacts to keep results and share outputs between Automations.

## Identity

Artifacts belong to one Repository.

Fields:

- `id`: stable UUID-backed identifier.
- `display_id`: typed short ID, such as `artifact-1a2b3c4d`.
- `name`: human-facing file name.
- `kind`: Artifact kind, such as `note`, `report`, `archive`, or `run.result`.
  JSON resources expose this field as `type`.
- `content_type`: detected or declared MIME content type.
- `size_bytes`: byte size.
- `storage_path`: Repository-local storage path for the Artifact bytes.
- `checksum_algorithm`: checksum algorithm (`sha256`).
- `checksum`: lowercase hexadecimal checksum of the stored bytes.
- `creatorActorRef`: optional immutable qualified creation Actor, independent
  of Run provenance and Links. Omitted when no creator Actor was recorded.
- `metadata`: producer-specific structured metadata; never creator evidence.
- `created_at`: creation timestamp.

Commands and web resources accept a full ID, typed display ID, raw ID prefix,
or Artifact name when the reference resolves uniquely.

## Links

Artifacts link to other Harbor resources using these fields:

- `artifact_id`: linked Artifact ID.
- `subject_type`: linked resource type, such as `run`, `post`, or `release`.
- `subject_id`: linked resource ID.
- `role`: relationship to the subject, such as `primary`, `supporting`,
  `input`, or `output`.
- `created_at`: Link timestamp.

## Common kinds

- `run.result`: primary result content for a Run.
- `agent.rendered_prompt`: rendered prompt input for a Run.
- `environment.bootstrap_diagnostic`: bounded JSON captured best-effort when a
  managed Environment fails to bootstrap. Linked to the failed Run with role
  `diagnostic` and named `environment-bootstrap-diagnostic.json`. Contains
  Environment lifecycle and admission state, container state, control-socket
  status, bootstrap timing, and a bounded container-log tail, without
  environment-variable dumps or unrestricted container inspect output.
  Collection errors are recorded inside the snapshot without replacing the
  Run's original bootstrap error.
- `note`: Markdown or text metadata linked to a resource such as a Post,
  outside its Message thread.
- `report`: generated report.
- `archive`: packaged output.
- `file`: generic persisted file.

The Artifact kind describes what the object is. The Link `role` describes why
it attaches to a subject: for example, Branch post shipping links `note`
Artifacts to a Post with roles such as `ship.deploy_note` and
`ship.changelog_entry`.

Post Anchors can also point to an Artifact as a discussion reference; an
Artifact Link records association and provenance.

## CLI

List Repository Artifacts:

```bash
hbr artifacts ls --repo my-repo --kind report --role supporting --limit 25
hbr artifacts ls --repo my-repo --json
```

Table output shows full typed IDs (`artifact-<uuid>`). `--kind` and `--role`
filter server-side. Harbor lists the newest Artifacts first and breaks ties by
descending ID. Each page holds up to 100 matches by default. Use `--limit` to
request 1 through 500.

To continue after the last Artifact on a page, pass the `nextBefore` value
from `--json` unchanged to `--before`. Keep the same filters. The last page
omits `nextBefore`. Start again without `--before` to see newer Artifacts.

```bash
page=$(hbr artifacts ls --repo my-repo --kind report --role supporting --limit 25 --json)
if before=$(jq -er '.nextBefore' <<<"$page"); then
  hbr artifacts ls --repo my-repo --kind report --role supporting --limit 25 --before "$before" --json
fi
```

Show Artifact metadata:

```bash
hbr artifacts show --repo my-repo artifact-1a2b3c4d
hbr artifacts show --repo my-repo artifact-1a2b3c4d --json
hbr artifacts show --repo my-repo artifact-1a2b3c4d --post post-8f3a21bc --json
```

Pass `--post` to inspect an Artifact in a specific Post Link context. Post
Artifact responses include `linkRole` (and also include `role`). Use
`hbr posts artifacts <post> --json` to list every Artifact linked to a Post.

Download a Repository Artifact:

```bash
hbr artifacts download --repo my-repo artifact-1a2b3c4d
hbr artifacts get --repo my-repo artifact-1a2b3c4d --output report.txt --json
hbr artifacts download --repo my-repo result.md --output result.md
```

`get` is an alias for `download`. With `--json`, file downloads print Artifact
and output-path metadata. When `--output -` writes bytes to stdout, only the
file bytes are written even if `--json` is passed.

List or download Artifacts for a Run:

```bash
hbr runs artifact ls run-d9e433ed
hbr runs artifact get run-d9e433ed result.md
hbr runs artifact download run-d9e433ed result.md
```

Create a Repository Artifact:

```bash
hbr artifacts add --repo my-repo dist/app.tar.gz --name app.tar.gz
hbr artifacts add --repo my-repo dist/app.tar.gz --json
```

Replace the Artifact occupying a Post role, including its content and metadata:

```bash
hbr artifacts update deploy-note.md --post post-12345678 \
  --role ship.deploy_note --kind note --content-type text/markdown
```

`update` uploads a new Artifact with the supplied name, kind, content type,
and content, then atomically replaces the selected Post-role Link (`set` is an
alias). `hbr artifact` is an alias for `hbr artifacts`.

`hbr artifacts add` uploads immediately and prints its typed ID, such as
`Artifact added artifact-1a2b3c4d`. Inside a Run, the request travels over the
Runtime socket and Harbor links the Artifact to the current Run before the
command returns; `--post` adds a Post Link in the same request. Outside a Run,
the command uses the public API and creates no Run Link. A successful command
means the Artifact and its requested Links are durable; transport errors fail
without printing a success line.

Delete or unlink a current-Run Artifact from inside a Run:

```bash
hbr artifact rm artifact-1a2b3c4d --reason "superseded"
hbr artifact unlink artifact-1a2b3c4d --reason "keep post link"
hbr artifact unlink artifact-1a2b3c4d --post "$HBR_POST_ID" --reason "duplicate"
```

From a normal checkout, remove only an Artifact's Link to a Post:

```bash
hbr artifacts unlink artifact-1a2b3c4d --post post-8f3a21bc --reason "superseded"
```

Omitting `--reason` on a Post unlink records `post artifact unlink` as the
audit reason.

Destructive Runtime Artifact operations require an exact Artifact ID or
display ID; names and short prefixes are rejected. Full deletion removes
Artifact bytes and metadata only when every Link belongs to the current Run.
When other Links exist, deletion is rejected: use `hbr artifact unlink` to
remove only the current Run Link, or pass `--post` to remove only the assigned
Post's Link.

## Gate reports for command Automations

A Gate is a named, permissioned checkpoint on a subject, such as a commit or a Post.
When a Run of a command Automation configured with a Gate succeeds or fails,
Harbor saves its log as a `report` Artifact named `gate-run.jsonl`.
The content type is `application/x-ndjson` and the link role is `supporting`.

The first JSON line contains these summary fields:

- `runId`, `gate` and `commit`: the Run, Gate and checked commit.
- `status`, `lastError` and `attempts`: the outcome, error and attempt count.
- `automationId` and `automationName`: the Automation that started the Run.
- `definitionRevision`: a hash identifying the Automation settings used by the Run.
- `postId`: the selected Post, or an empty string when none was selected.
- `output`: whether all output was saved and the last saved log entry ID.

The remaining lines contain Run log entries. Harbor redacts sensitive values
before saving log entries and marks truncated output.

Harbor links the report to the Run and the Gate result for that commit.
Posts showing the commit display the Gate and its report. To add a direct
attachment, pass `--post <post>` to `hbr auto run`. You need `post.read` and
`post.metadata` on that Post. Harbor creates and links the report itself,
so the Automation needs no `run_as` Identity or permissions on Harbor to publish it.

Harbor creates at most one report per Run and does not recreate it after deletion.
Running `hbr runs retry <run>` starts a new Run, which gets its own report.
When more than one Run checks the same commit, the Gate shows the result
Harbor recorded last. Results for different commits stay separate.
Canceled, interrupted, dead and superseded Runs neither update the Gate
nor create a Gate report.

## Web resources

Repository-scoped Artifact endpoints:

```text
POST   /{repo}/artifacts
GET    /{repo}/artifacts
GET    /{repo}/artifacts.json
GET    /{repo}/artifacts/{artifact}
GET    /{repo}/artifacts/{artifact}.json
GET    /{repo}/artifacts/{artifact}/download
DELETE /{repo}/artifacts/{artifact}
```

`GET /{repo}/artifacts.json` accepts `kind`, `role`, `limit` and `before`.
It returns an `artifacts` array. When more matches remain, pass the response’s
`nextBefore` as the next request’s `before` query parameter. An invalid cursor
returns HTTP 400.

`POST /{repo}/artifacts` accepts a streaming binary body with
`Content-Type: application/octet-stream` and a UTF-8 JSON
`Hbr-Artifact-Metadata` header (up to 16 KiB) carrying `name`, `type`, `role`,
`postRef`, `contentType`, `checksumAlgorithm`, `checksum`, `metadata`,
`replaceRole`, and `mutationKey` (without `contentBase64`). Clients should
send `sha256` and the complete payload's hexadecimal checksum. `hbr` hashes
the file before streaming it and detects if the source file changes between
passes.

The raw upload limit defaults to **4 GiB** (`4,294,967,296` bytes). Operators
can change it with `hbr serve --artifact-max-upload-bytes <bytes>`. Oversized
uploads receive HTTP `413` naming the effective limit and flag. Reverse
proxies can enforce smaller size limits or shorter timeouts. Server memory
usage stays bounded regardless of payload size, while disk space is needed for
the full staged payload.

Harbor stages uploaded bytes, computes SHA-256, verifies any client-supplied
checksum, and publishes the Artifact metadata and Run or Post Links together
only after the stream finishes and checks pass. Errors or canceled requests
remove staged bytes. Role replacement sends a stable `mutationKey` so retries
do not switch the role twice; ordinary adds do not automatically retry after
ambiguous delivery.

JSON/base64 uploads are also accepted up to a 64 MiB request body (subject to
the raw upload limit). Use the streaming binary interface for large Artifacts;
`hbr` always uploads over the binary endpoint with a SHA-256 checksum. Inside
a Run, Harbor attaches the current Run Link from the Runtime session rather
than from client fields.

Collection endpoints list persisted Artifacts across the Repository. Member
endpoints return HTML or JSON metadata, and `/download` serves bytes with a
download disposition.

`DELETE /{repo}/artifacts/{artifact}` accepts `reason`, `unlink`, and
`postRef`, and requires an exact full Artifact ID or typed display ID. By
default, Harbor deletes bytes and metadata only when every Link belongs to the
current Run. With `unlink`, Harbor removes only the current Run Link
(`hbr artifact unlink`, or alias `hbr artifact rm --unlink`). With `unlink`
and `postRef`, Harbor removes only the Link for that Post (available under
normal Repository permissions, and restricted to the assigned Post in
Runtime). Harbor records `artifact_deleted`, `artifact_unlinked`, or
`artifact_link_deleted` Events with Artifact ID, name, size, deleted Link
context, reason, and Run ID when applicable.

## JSON shape

Example Artifact response:

```json
{
  "id": "1a2b3c4d-aaaa-bbbb-cccc-123456789abc",
  "displayId": "artifact-1a2b3c4d",
  "name": "deploy-note.md",
  "type": "note",
  "role": "ship.deploy_note",
  "contentType": "text/markdown; charset=utf-8",
  "sizeBytes": 2048,
  "checksumAlgorithm": "sha256",
  "checksum": "7f83b1657ff1fc53b92dc18148a1d65dfa1355e8e8f0f6fd1b46d037f4f0f1a0",
  "createdAt": "2026-06-04T19:00:42Z",
  "metadata": {}
}
```

`role` appears when the Artifact is returned through a subject Link, such as a
Post Artifact listing.

## Storage

Artifact metadata lives in the Repository database, and Artifact bytes live
under the Repository storage root. Harbor validates storage paths before
serving content so bytes are never served outside that root.

Checksums are server-computed integrity metadata; client-supplied checksums
act as upload assertions. `hbr` downloads stream to a temporary file beside
the destination, verify size and SHA-256 when recorded, and rename into place.
Failed or canceled downloads remove the temporary file and preserve any
existing destination. `--output -` verifies in a temporary file before writing
to stdout, so it requires temporary disk space equal to the Artifact size.
Transfer requests cancel on interruption rather than using the short JSON API
timeout.

## Retention policy

Configure Repository Artifact retention in `.hbr` under `repo {}` with
`artifact_retention` blocks:

```hbr
repo {
  artifact_retention ship_notes {
    match {
      link.subject_type == "post"
      link.role == "ship.deploy_note"
    }
    action = keep
  }

  artifact_retention run_diagnostics {
    match {
      artifact.type == "agent.final_message"
      artifact.metadata.capturedBy == "runtime"
    }
    action       = quota
    bucket       = "run-diagnostics"
    quota        = 1GiB
    max_idle     = 168h
    delete_order = oldest
  }
}
```

Harbor evaluates `artifact_retention` blocks in loaded Configuration order.
The first matching rule sets the Artifact's retention decision. Artifacts that
match no rule stay protected with reason `unmatched`.

Supported match fields:

- `artifact.type`
- `artifact.name`
- `artifact.content_type`
- `artifact.size_bytes`
- `artifact.created_at`
- `artifact.metadata.<key>`
- `link.subject_type`
- `link.role`
- `link.created_at`

Retention `match` blocks use the same operators as Automation Conditions:
`==`, `!=`, `in`, `not in`, `contains`, `not contains`, `exists`, and
`absent`.

Rules with any `link.*` field evaluate against each Artifact Link and match
when one Link plus the Artifact fields satisfy every condition. Rules without
`link.*` fields evaluate only Artifact fields (using the first Link only for
preview display if present).

Supported actions:

- `keep` or `keep_forever`: protect matching Artifacts.
- `quota`: delete eligible matching Artifacts toward the bucket's byte target.
  Protected Artifacts can prevent a bucket from reaching its target.

Quota rules also accept:

- `bucket`: grouping key for byte accounting (defaults to the rule binding).
- `quota`: target retained bytes for the bucket (defaults to `0`). Prefer
  binary units such as `512MiB` or `5GiB`; decimal `KB`, `MB`, and `GB` are
  also accepted.
- `max_idle`: delete matching Artifacts whose idle time reaches this duration,
  even while the bucket is under quota. Artifact retention uses `created_at`
  as `last_used_at`.
- `min_idle`: protect recent Artifacts from quota and `max_idle` deletion
  until this duration elapses (using `created_at` as `last_used_at`).
  Protected Artifacts can temporarily leave a bucket over quota.
- `min_age`: accepted in Configuration, with no effect on deletion timing.
- `delete_order`: `oldest` or `least_recently_used`.

Rules sharing a `bucket` share bucket-level settings. Repeated rules may set
`quota`, `delete_order`, and `max_idle` on one rule or repeat identical
values; conflicting values for the same bucket fail validation.

If `artifact_retention` rules are configured and the Repository database
cannot be opened, retention planning fails and deletes nothing.

## Related

- [Runs](runs.md): Run state, results, and Run Artifact views.
- [Inside a Run](run-runtime.md): Runtime contract for adding Artifacts.
- [Prompt templates](prompt-templates.md): rendered prompt Artifacts.
- [Web resources](web-resources.md): web resource conventions.

## Directory artifacts

Publish a folder as one immutable snapshot, preserving file paths and empty
subdirectories:

```sh
hbr artifacts add ./fieldnote --post post-8f3a21bc --kind report
hbr artifacts members artifact-1a2b3c4d --json
hbr artifacts download artifact-1a2b3c4d --member transcript.json --output -
hbr artifacts download artifact-1a2b3c4d --restore --output ./restored-fieldnote
hbr artifacts download artifact-1a2b3c4d --output fieldnote.zip
```

The default download is a ZIP archive named `<artifact-name>.zip`. `--member`
downloads one exact relative path and verifies its size and SHA-256.
`--restore` verifies the archive and each member while extracting to private
sibling staging, then publishes the directory with an atomic no-replace rename
into a destination that does not exist (never merging into an existing tree).
Use a trusted destination parent directory. Atomic restore works on Linux,
macOS, and Windows; platforms or filesystems lacking the required rename
primitive return an error instead of weakening the guarantee. `--member` and
`--restore` are mutually exclusive.

Restore sets file mode `0600` and directory mode `0700` without restoring
source modes, ownership, or timestamps. Symlinks and special files are
rejected, including symlinks inside an uploaded source tree. Directory uploads
set their own content type; passing an incompatible `--content-type` fails.

### Package contract, version 1

Directory Artifacts have content type `application/vnd.harbor.directory+zip`.
The stored bytes are an uncompressed ZIP (Store method only) containing
regular file entries and one reserved root entry, `.hbr-artifact.json`:

```json
{
  "version": 1,
  "members": [
    {
      "path": "README.md",
      "size": 1,
      "mediaType": "text/markdown",
      "sha256": "2d711642b726b04401627ca9fbac32f5c8530fb1903cc4db02258717921a4881"
    }
  ],
  "directories": ["frames", "empty"]
}
```

`directories` is optional and lists every directory, including empty ones and
all member parent directories; directory entries are not ZIP file entries.
Unlisted parent directories are rejected. Every non-manifest ZIP entry must
appear once in `members` and vice versa. Harbor rejects unknown manifest
fields, unsupported versions, encrypted or compressed entries, symlinks,
special files, ZIP64, multi-disk archives, prefixed archives, and central
directories over 16 MiB. Each member's lowercase hexadecimal SHA-256, size,
and ZIP CRC must match its bytes, and `mediaType` must parse as a MIME type.
The Artifact's top-level checksum and size cover the complete ZIP, including
the manifest.

Fixed package limits apply in addition to the server's raw upload limit
(streaming enforces the smaller limit and rejects known oversized bodies
before staging):

- 10,000 files and recorded directories combined.
- 4 MiB manifest; 512 MiB per file; 1 GiB total file content.
- 1 GiB + 20 MiB maximum ZIP size.
- 1,024 UTF-8 bytes per path and 255 bytes per segment.

Paths must be canonical, relative, NFC-normalized UTF-8 using `/` separators.
Harbor rejects absolute paths, empty/`.`/`..` segments, backslashes,
Windows-reserved punctuation (`:<>"|?*`), control characters, trailing dots or
spaces, Windows device names, the reserved root `.hbr-artifact.json`
(case-insensitive), duplicate paths, Unicode case-fold collisions (including
directory prefixes), and file/directory conflicts. Storing uncompressed files
bounds expansion and allows byte-range serving.

Harbor stages and validates the complete package before creating the Artifact
record or any Post or Run Links. All members share one Artifact ID, metadata,
Repository permissions, roles, and retention lifecycle; members cannot be
retained, replaced, or deleted separately. Harbor records `version`,
`memberCount`, and `unpackedSizeBytes` under `metadata["harbor.directory"]`
while keeping other producer metadata. Failed validation removes staged bytes
and publishes nothing.

### Browser and member resources

The Artifact page displays a file tree beside the rendered root `README.md`
(case-insensitive), or a file prompt if none exists. Markdown links resolve
relative to the selected member inside the package. Markdown is sanitized;
safe text, JSON, and HTML source render in the code viewer. Raster image
previews cap at 20 MiB; text, JSON, and Markdown previews cap at 1 MiB. Audio
uses native browser controls with byte-range seeking. Only supported raster
image and audio types serve inline; HTML, SVG, and executable content cannot
load through the inline member route.

Repository-scoped member URLs under `/<repo>/artifacts/<artifact>`:

- `/members.json`: versioned manifest and member inventory.
- `/files/<relative-path>`: member preview page.
- `/content/<relative-path>`: inline raster image or audio bytes, with byte
  ranges, `nosniff`, and a restrictive Content-Security-Policy.
- `/download/<relative-path>`: member download attachment.
- `/download`: full-package ZIP download attachment.

URL-encode each path segment when building member links. All member routes
enforce Repository and Runtime Artifact-read permissions. Post attachment
lists show package name, archive size, file count, and an **Open** link.
Retention or deletion removes the package and makes all member routes
unavailable; unlinking one Post keeps a package still linked elsewhere.

Single-file Artifacts and opaque `.tar.gz` or ZIP uploads are stored and
downloaded as single files. `index.html` inside a directory Artifact is shown
as source or downloaded, never rendered as live HTML.

## Creation Actor

`creatorActorRef` records the immutable Actor that created an Artifact:

- HTTP and CLI uploads (including `hbr artifacts add`, `hbr artifacts update`,
  and directory Artifacts) record the authenticated request Actor. Creator
  fields in request bodies are rejected, and metadata never supplies creator
  attribution.
- Agent results and Runtime-published Artifacts record the Run's executing
  Actor independently of the Run Link.
- Server-generated Artifacts without an acting Actor (such as
  `agent.rendered_prompt` and `environment.bootstrap_diagnostic`) omit
  `creatorActorRef`.

Metadata edits and Link changes preserve `creatorActorRef`. Replacing a Post
role with `hbr artifacts update` creates a new Artifact with its own
`creatorActorRef` while keeping the replaced Artifact's attribution unchanged.
