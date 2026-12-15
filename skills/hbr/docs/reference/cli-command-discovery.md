# CLI command discovery

`hbr help --json` emits the CLI command inventory for Agents and other
programmatic callers. This reference defines the discovery document and how
Harbor reports command placement, permission checks, and help context.

Standard `hbr help`, `hbr help <command>`, `--help`, and `--help-all` text
output works normally.

Successful discovery writes one JSON document followed by a newline to stdout,
writes nothing to stderr, and exits zero. Startup or validation failures write
no JSON, report the error on stderr, and exit nonzero. Inside a Run, a missing
or malformed permission snapshot fails discovery instead of reporting an
`unknown` decision.

## Human inspection

Resource `show` headers begin with a typed short ID, whether you select a name
or an ID. Names remain labeled fields, command inputs, and Configuration
references. Related resources use typed handles, with names alongside when
available.

Default output shows the facts needed to inspect the resource. Use `-v` or
`--verbose` for expanded inspection, including full IDs, exact timestamps, and
execution details. Use `--json` for structured output and `runs logs` for raw
logs. Color highlights resources and states; piped output remains plain text.

Run inspection shows its captured Automation and Action. Editing or removing an
Automation does not rewrite the execution recorded by an earlier Run. Timing
labels distinguish execution duration from age: `Succeeded in 4s · finished
52s ago`, `Running for 12s`, or `Queued 12s ago`.

## Version 1 document

The top-level object has these fields:

- `schema_version`: currently `1`. Additive fields may be added within a
  version; removing a field, changing its type or meaning, or changing an enum
  value requires a new version.
- `placement`: `client`, `runtime`, or `server`.
- `help_relevance`: the inferred concise-help context: `client`, `runtime`,
  `server`, or `all` when you request complete human discovery.
- `help_evidence`: one of `explicit`, `runtime`, `configured_client`,
  `missing_config`, `unreadable_config`, `malformed_config`,
  `unavailable_config_path`, or `complete_discovery`.
- `help_detail`: optional diagnostic detail for a help fallback.
- `commands`: runnable commands in ascending command-path order.

Each command contains:

- `path` and `summary`: full command path and short description.
- `placements`: declared placements in the fixed `client`, `runtime`, `server`
  order.
- `concise_help_relevant`: whether the selected human help surface includes the
  command. Ordinarily that is concise help in the inferred context, where a
  conclusive Runtime permission denial excludes the command. When
  `help_relevance` is `all`, it reflects the complete-help surface, including
  denied commands.
- `authority_requirement`: `null` for an unmodeled command, otherwise an object
  in one of two mutually exclusive shapes:
  - `{"operation":"post.read"}` names one canonical typed operation.
  - `{"all_of":["post.read","git.read"]}` names a conjunction of two or more
    distinct canonical typed operations. Every operation is required. The
    conjunction is `denied` when any component is denied, `allowed` only when
    every component is allowed, and `unknown` otherwise.
- `authority_decision`: `allowed`, `denied`, or `unknown`. `unknown` means
  unverified, not authorized. Client and server decisions are always `unknown`.
  Runtime decisions use only the frozen permissions obtained from the Runtime
  socket; target-dependent decisions remain `unknown`.
- `available`: effective advisory availability in this invocation context.
- `unavailability_reason`: `wrong placement`, `authority denied`, or the empty
  string when available.

Discovery lists every registered runnable command regardless of concise-help
relevance or effective availability. It omits internal commands, structural
parent groups, hidden commands, and descendants of hidden groups. Harbor
evaluates placement before permissions, so a command excluded by placement
reports `wrong placement` even when permissions would also deny its operation.
An `unknown` decision leaves enforcement to the command handler and server.
