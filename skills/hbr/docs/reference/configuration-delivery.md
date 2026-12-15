# Configuration delivery and recovery

Configuration is the `.hbr` files in a Repository that declare its resources
and permissions. Use this reference when committed Configuration differs from
effective settings. A successful Git push proves publication, not delivery.

## Find the blocked work

For a Repository named `harbor-demo`:

```bash
hbr config status --repo harbor-demo --json
hbr runs ls --repo harbor-demo --automation apply_configs --json
hbr auto show --repo harbor-demo apply_configs
```

Use the Run ID from the list to inspect its detail and logs:

```bash
read -r -p 'Run ID to inspect: ' run_id
hbr runs show "$run_id"
hbr runs logs "$run_id"
```

The Run names its applying Identity, approval reason, source commit and failure.
Logs show the commit being applied and apply diagnostics. Status reports delivery
receipts, validation and diagnostics; permission restrictions can redact them.
An absent, disabled or unmatched Automation creates no apply Run. Inspect its
stored Trigger and enablement, rather than assuming the declaration is effective.
Use an explicit apply to bootstrap or repair delivery.

## Select the source

`hbr config apply` reads the server's Git content, not local edits.
It accepts one source:

- Omit both flags to select `refs/heads/main`.
- `--ref` resolves that ref on the server. The default `main` selection also
  checks that `main` still names the candidate during delivery. If it moves,
  compare receipts before concluding that your candidate applied.
- `--commit` selects that exact commit, even after `main` moves. Use a full
  commit ID for a repeatable request. The commit must exist on the server.

A `config_apply` Action selects `.hbr` from its pinned source commit:

- An explicit `checkout { ref = "refs/heads/main" }` resolves the ref when
  Harbor creates the Run.
- An explicit `checkout { commit = "event.commit" }` selects the Event's commit;
  Events without a commit cannot supply it. A literal commit selects that commit.
- Without `checkout`, a Git Event supplies its commit. Other Events use the
  available ref, defaulting to `refs/heads/main`.

Approval and retry retain that source, Event and Automation snapshot.
They do not read a newer ref tip. An older approved Run can therefore replace
newer effective settings. Confirm its pinned commit before approving or retrying.
To apply newer Configuration, make a new request selecting its commit.

## Approve a held Run

When a non-system Event's Actor lacks `automation.execute`, Harbor holds the
matching Run as `awaiting_approval`. No execution starts. System Events proceed
automatically. A newer held Run for the same Automation and Scope supersedes
the older held Run.

After inspecting the chosen Run, an Actor with `run.read` and
`automation.execute` approves it:

```bash
hbr runs approve "$run_id"
hbr runs watch "$run_id" --repo harbor-demo
hbr config status --repo harbor-demo --json
```

Approval authorizes execution under the selected Run Identity and its existing
limits. It does not lend the approver's permissions to the Run. Canceling and
retrying a held Run preserves the approval requirement.

## Recover a failed apply

A failed Run can mean invalid declarations, an ownership conflict, or a refused
protected selection. Read its diagnostics before choosing a recovery.
A rejected candidate has not necessarily changed effective settings; compare
component receipts before concluding that nothing changed.

Fix invalid declarations or ownership conflicts in the owning Configuration,
push the corrected commit and preview it. Then apply that commit explicitly.
For an authorized direct recovery of a published checkout commit:

```bash
candidate=$(git rev-parse HEAD)
hbr config preview --repo harbor-demo --commit "$candidate"
hbr config apply --repo harbor-demo --commit "$candidate"
hbr config status --repo harbor-demo --json
```

For a retryable execution failure with unchanged inputs and sufficient existing
Run limits, retry the inspected Run:

```bash
hbr runs retry "$run_id"
hbr runs ls --repo harbor-demo --automation apply_configs
```

Retry creates a new Run. Inspect and watch its new ID. A dispatch diagnostic
of type `automation.dispatch_blocked` is not retryable; repair the stored
Automation and start a new Run.

A direct apply uses your permissions, independent of the failed Run's limits.
It does not change that Run's recorded outcome. Neither an empty commit nor
widening an admitted Run's limits is a recovery step.

## Recover interrupted delivery

Apply and preview wait without a fixed CLI request deadline. Ctrl-C or SIGTERM
cancels the request but does not roll back committed server work.
Even an HTTP error can follow a successful component commit.

Inspect `hbr config status --repo harbor-demo --json` and compare:

- `requestedCommit`: the candidate requested for delivery.
- `hostAppliedCommit`: committed permissions.
- `repositoryAppliedCommit`: applied Repository resources.
- `completedCommit`: delivery acknowledged as complete.
- `incompleteComponent` and `diagnostics`: the remaining work and failure.

`partially-applied` means some work committed. Permission removals commit before
Repository resources; later failure does not restore removed permissions.
Do not equate `sourceCommit` or an old application timestamp with completion of
the latest request.

Retry the original commit using the original connection and Identity:

```bash
read -r -p 'Original requestedCommit: ' requested_commit
hbr config apply --repo harbor-demo --commit "$requested_commit"
hbr config status --repo harbor-demo --json
```

Confirm the original commit from your request if status now names another one.
Startup and periodic recovery resume recorded incomplete delivery with its
pinned inputs. They do not discover and apply new Git commits or retry Runs.
Recovery backs off from 30 seconds to five minutes. A new delivery request or
permission change makes recovery eligible sooner. Waiting supplies no permission.
A successful recovery has matching requested and completed commits with no
incomplete component. Compare the component receipts for partial effects.

## Permission boundaries

Permission to push or merge does not imply permission to apply Configuration.
The CLI apply requires `git.read` and `automation.configure`. The built-in
Action requires its selected Identity to read Git. Both paths check protected
selections against the applying Actor, including privileged Services and Identity
selection. New or changed privileged Service bindings require
`service.privileged`; an unrelated edit to an existing binding does not.

Status requires `git.read`. Run listing, detail and logs require `run.list`,
`run.read` and `run.logs`, respectively. Retry also requires `run.retry`.
Permission diagnostics require `config.authority.preview`; skipped preview
validation needs a holder of that permission to check the same candidate.
These diagnostic permissions do not authorize an apply.

Current permissions and credential limits remain effective. Live revocation
can refuse approval, retry or delivery after an earlier successful preview.
A new Grant cannot widen a Run's frozen admission limits. Follow the refusal's
Grant request instructions when access within those limits is missing.
For a deliberately broader apply, use a separately authorized caller or admit
new work under reviewed Configuration. Never switch credentials to evade a
Runtime refusal. See [Runtime access](run-runtime.md).
