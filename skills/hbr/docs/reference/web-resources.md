# Web resources

Harbor exposes Repository objects as web resources. Each resource has one
canonical URL and can be represented as HTML, JSON, raw text, binary content,
a patch, or another content type depending on what the client requests.

The web UI, browser fetches, CLI commands, and Automations share the same
resource model. The stable object is the Repository concept itself: a tree,
blob, commit, Post, Automation, Run, log, or Artifact. Representation is a
view of that resource, not a separate identity.

## URL shape

Human-facing Repository URLs are Repository-centric and predictable:

```text
/{repo}
/{repo}/tree/{path...}?ref={ref}
/{repo}/blob/{path...}?ref={ref}
/{repo}/commit/{sha}
/{repo}/commits?ref={ref}
/{repo}/compare/{base}...{head}
/{repo}/diff/{base}...{head}
/{repo}/posts
/{repo}/posts/{post}
/{repo}/automations
/{repo}/automations/{automation}
/{repo}/sync-targets
/{repo}/sync-targets/{target}
/{repo}/runs/{run}
/{repo}/runs/{run}/logs
/{repo}/runs/{run}/logs.stream
/{repo}/runs/{run}/artifacts/{artifact}
/{repo}/settings
```

Git smart HTTP transport uses the `.git` suffix:

```text
/{repo}.git/info/refs
/{repo}.git/git-upload-pack
/{repo}.git/git-receive-pack
```

Installation pages live under `/-/`: documentation at `/-/docs/`, Account at
`/-/account`, and Administration at `/-/administration`. Documentation is public;
Account and Administration require a browser session and applicable permissions.
System callbacks and internal assets live under `/_hbr`.

Harbor reserves these first path segments for installation and system routes:
`-`, `_hbr`, `api`, `auth`, `health`, `up`, `sw.js`, `manifest.webmanifest`,
and `.well-known`. Creating a Repository under one of these segments fails,
including names with a `.git` suffix. Unknown installation and system paths
stay in their namespace and never resolve to a Repository.

Names such as `docs`, `docs/team`, `docs.json`, `account`, `account/team`, and
`administration` address ordinary Repositories.

Harbor serves its embedded user documentation without requiring sign-in:

```text
/-/docs/
/-/docs/{slug}
/-/docs/{file}.md
/-/docs.json
```

`GET /-/docs` redirects to `/-/docs/`. Pass `?q={query}` to search documentation
pages. Each page links to its raw Markdown file at `/-/docs/{file}.md`, and
`/-/docs.json` returns the page index.

Repository names may contain slashes, such as `team/demo`. Harbor resolves the
registered Repository name before interpreting the remaining path as a
resource route. Exact Repository roots win for every HTTP method: if a
Repository named `foo/posts` exists, `/foo/posts` addresses that Repository
root and `/foo/posts/posts` addresses its Posts collection.

Known representation suffixes such as `.html`, `.json`, `.md`, and `.txt` do
not reserve names. Harbor resolves the exact Repository name first; if no
exact Repository matches, a known suffix selects an alternate representation
of the base Repository resource.

## Representations

Resources support content negotiation through `Accept` headers, `format=<name>`
query parameters, and format suffixes. Suffixes make URLs easy to copy,
bookmark, and use from clients that do not set `Accept`.

Examples:

```text
/hbr/blob/README.md?ref=main
/hbr/blob/README.md.html?ref=main
/hbr/blob/README.md.json?ref=main
/hbr/blob/README.md.raw?ref=main
/hbr/blob/README.md?ref=main&format=raw

/hbr/diff/main...feature
/hbr/diff/main...feature.html
/hbr/diff/main...feature.json
/hbr/diff/main...feature.patch
```

Without a suffix, browser navigation receives HTML and programmatic clients
can request another representation with `Accept` or `format=<name>`.
`format=raw` always requests direct blob bytes.

Common media types:

```text
text/html
application/json
text/plain; charset=utf-8
application/octet-stream
text/x-diff
text/x-patch
text/markdown
```

Exact resource identifiers and Git filenames always win over format suffixes.
Harbor resolves the requested identifier or path first. If that object exists,
suffixes stay part of its name and clients use `Accept` or `format=` to choose
another representation. If the exact object does not exist and the last path
segment ends in a known suffix, Harbor strips the suffix and serves that
representation of the base object.

`Accept` and `format=<name>` are the unambiguous selectors; suffixes such as
`.json`, `.md`, `.txt`, and `.raw` are conveniences when they do not collide
with an exact name.

## Repository content

Repository trees and blobs are addressed by Repository, ref, and path:

```text
/{repo}/tree/{path...}?ref={ref}
/{repo}/blob/{path...}?ref={ref}
```

Tree resources return directory entries for one path at one resolved commit.
Blob resources return file metadata and renderable content. Raw bytes are the
raw representation of a blob resource, requested with `Accept`, `format=raw`,
or an unambiguous `.raw` suffix.

When `ref` is omitted, Harbor resolves the Repository's symbolic `HEAD`. Every
tree and blob response reports both the requested ref and the resolved commit
ID. Keeping `ref` as a query parameter avoids ambiguity between branch names
and file paths that contain slashes.

JSON tree responses include the resolved commit, requested ref, current path,
breadcrumbs, and entries (`name`, `path`, object type, mode, object ID, and
size when available). JSON blob responses include the resolved commit,
requested ref, path, object ID, size, detected content type, renderability,
truncation state, and inline content when within render limits.

Harbor reads content directly from bare Git repositories without a working
checkout or repository-wide index, enforcing render limits before loading
blob bytes.

Blob URLs can select lines with a fragment:

```text
/{repo}/blob/{path...}?ref={ref}#L12-L20
```

Keep `ref` in the query string. When this canonical local URL appears in a
Post Message, the web view resolves it from Git at render time and renders a
bounded inline excerpt without storing a copy of the source. Use a commit ID
for stable review evidence and a branch ref only when the excerpt should track
current content.

## Commits and diffs

Commit and diff resources use these URLs:

```text
/{repo}/commit/{sha}
/{repo}/commits?ref={ref}
/{repo}/compare/{base}...{head}
/{repo}/diff/{base}...{head}
```

Commit list resources expose the requested ref, resolved commit, recent
commits, and truncation state. Commit detail resources expose metadata,
parents, message body, changed files, and links to related Posts or Runs.

Commit resources support HTML, JSON, Markdown, and plain text. Raw Git commit
object bytes are not exposed through `.raw`.

Diff resources expose the comparison as HTML, JSON, or Git patch output. JSON
diff responses preserve structured file and line data for diff rendering,
comments, annotations, and line selection.

## Posts, comments, and Anchors

Posts are Repository-local web resources:

```text
/{repo}/posts
/{repo}/posts/{post}
```

A Post can anchor to a Repository, ref, commit, file, line range, diff, Run,
or Artifact. File and line Anchors record the Repository, resolved commit,
path, and optional line range.

JSON Post responses include Messages, Tags, Links, Anchors, status, Actor
snapshots, and timestamps. HTML Post pages render the conversation and
anchored code context together. Line comments and code discussions attach to
Posts through Anchors rather than a separate comment model.

## Runs, logs, and Artifacts

Runs and their outputs use these URLs:

```text
/{repo}/runs/{run}
/{repo}/runs/{run}/logs
/{repo}/runs/{run}/logs.stream
/{repo}/runs/{run}/artifacts/{artifact}
```

Run HTML and JSON expose status, Trigger context, timeline, result, recent
logs, and Artifacts. Log resources support HTML, JSON, and plain text;
`logs.stream` streams live Run output for the web page.

Artifact resources expose metadata as JSON and content as raw bytes.
Browser-safe Artifacts can be served inline; other Artifacts download as
attachments.

Post Markdown can link to a Repository Artifact with
`[label](artifact:artifact-12345678)` (display ID or full UUID), which opens
the Artifact viewer page `/{repo}/artifacts/{artifact}` with a separate
`/download` action. Markdown can embed Repository Artifact images with
`![alt](artifact:artifact-12345678)` or
`![alt](/{repo}/artifacts/artifact-12345678)`. Harbor resolves the reference
within the Post's Repository to `/{repo}/artifacts/{artifact}/content`, which
serves PNG, JPEG, GIF, WebP, and AVIF inline and rejects SVG and non-image
content. Unavailable Artifacts render a labeled fallback link. External inline
images require HTTPS.

## API routes

Installation-level JSON endpoints live under `/api/v1`:

```text
/api/v1/status
/api/v1/repos
/api/v1/repos/{repo}
/api/v1/secrets
/api/v1/runs
```

`/api/v1` serves endpoints that do not map to one Repository resource:
Repository creation and listing, host Secrets, host-level Runs, Mirror
management, Run cancellation (`POST /api/v1/runs/{run}/cancel`), and server
status.

`GET /api/v1/environment-providers`, `GET /api/v1/version`, and authenticated
`GET /api/v1/status` require `diagnostics.read` on `@installation`.
Administrators receive this permission on new installations; `repository.*`
excludes it. Authenticated status includes installation Environment
reconciliation counts and outcomes. Anonymous `GET /api/v1/status`, `HEAD`
requests, `/health`, and `/up` return liveness only.

Repository resource URLs handle addressable Repository objects, alternate
representations, and Repository-local JSON mutations:

```text
/{repo}/blob/README.md?ref=main
/{repo}/blob/README.md.json?ref=main
/{repo}/blob/README.md?ref=main&format=raw

/{repo}/posts
/{repo}/posts/{post}/comments
/{repo}/posts/{post}/metadata
/{repo}/automations/{automation}/runs
/{repo}/sync-targets/{target}/runs

/api/v1/runs/{run}/cancel
```

## Authentication

Resource endpoints use the same authentication and permission checks as
`/api/v1`. Browser sessions use secure HTTP-only cookies with same-origin CSRF
protection on mutations. CLI and Automation clients use token authentication.

Harbor checks permissions against the target resource, not only the route
prefix. A User who can read a Repository can read its content, Posts, Runs,
logs, and Artifacts according to Repository Policies. Mutations check the
corresponding write permissions. Installation permissions control `/api/v1`
endpoints that do not map to one Repository resource.

## Durable mutation retry keys

Three JSON mutations accept an optional `mutationKey` so clients can safely
retry the same request after an ambiguous transport failure:

- `POST /{repo}/posts` (Post creation without `createHeadRefFrom`)
- `POST /{repo}/posts/{post}/comments` (Post Message creation)
- `POST /{repo}/artifacts` when `replaceRole=true`, exactly one Post is
  linked, and an explicit `role` is supplied (the `hbr artifacts update`
  operation)

Harbor records the key and result atomically with the mutation. Replaying an
identical request returns the original result without creating a duplicate
Post, Message, or Artifact role link. Reusing a key with different request
content fails. `hbr` supplies stable keys and retries these three operations.

All other mutations are single-attempt and do not support `mutationKey`,
including Post creation with `createHeadRefFrom` (which also creates a Git
ref), Message editing, metadata or Anchor replacement, Tags, Links,
Assignment, lifecycle changes, snapshots, and ordinary Artifact creation.

## Caching

Representations tied to immutable object IDs are cacheable by object identity.
Representations tied to mutable refs resolve the ref first and report the
resolved commit in the response.

Content responses include the metadata clients and intermediaries need to
cache safely:

- Repository name
- requested ref
- resolved commit
- path
- object ID
- content type
- size
- truncation state

Large directory listings use limits and cursors. Oversized or binary blobs are
not loaded into memory for inline rendering and return metadata with raw
download links.

### Native Mermaid diagrams

Post Messages and rendered Repository Markdown support fenced `mermaid`
blocks. Use them for editable diagrams that explain relationships, workflows,
or architecture; use Artifact images for screenshots and fixed visual
evidence. Harbor renders Mermaid diagrams natively; supported syntax and
layout can differ from Mermaid.js. Source and copy controls stay available,
with readable source shown if rendering fails or JavaScript is disabled.
**Fit width** scales height proportionally with page scrolling; **Actual size**
enables scrolling for wide diagrams.
