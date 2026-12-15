# Configuration

Configuration is the `.hbr` files in a Repository that declare its Agents,
Images, Environments, Automations, Sync targets and permissions. Review them like
code. A `config_apply` Automation or
`hbr config apply` makes a committed candidate effective; a Git push alone
does not apply it.

The CLI remains available for bootstrapping, experiments, and imperative
operations. For durable team configuration, prefer `.hbr` files so changes are
visible in Git history and can be reviewed before they affect repository
behavior.

## Choose how to configure

Use commands to try a resource. Keep shared settings in `.hbr` so your team
can review and apply them together. File-managed resources must be changed
through their declarations.

For temporary Automation inputs and command-managed definitions, see
[Automations made by command](reference/automation-configuration.md).

## Layout

A Repository can keep configuration in one file or split it by resource:

```text
.hbr/
  agents.hbr
  automations.hbr
  environments.hbr
  sync.hbr
  agents/
    coder.md
  prompts/
    post-assigned.md
```

Select `profile { version = "hbr-blocks/v2" }` once across the directory.
Put repository resources inside `repo {}`. Harbor reads `.hbr` files recursively
in one shared namespace. Imports are unsupported. `file()` reads supporting
content within the declaring file's subtree.

[The `.hbr` language](reference/hbr-blocks.md) covers syntax, loading rules,
resource identity and complete declarations.

Declaration bindings identify file-managed resources and serve as their Harbor
names. The optional `name` field sets a different external name for the same
resource.

## Set up delivery

A standard new Repository applies its starter Configuration once during creation.
It includes `apply_configs`, an Automation that applies pushes to `refs/heads/main`.
An empty Repository or an existing Repository without that Automation needs an
explicit first apply.

This complete Configuration declares delivery without an Environment or Docker:

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  automation apply_configs {
    action = config_apply { paths = [".hbr"] }
    enabled = true
    run_as = repository
    scope = repository
    concurrency = concurrency { limit = 1 }
    trigger on repo_push { ref.name == "refs/heads/main" }
  }
}
```

`run_as` selects the applying Identity. `policies` can narrow its permissions.
Omitting `run_as` gives the Run no permission to call Harbor. Select only an
Identity and permissions you are authorized to configure.

From a checkout of `harbor-demo`, save the declaration as `.hbr/apply.hbr`.
Use the existing declaration instead if the Repository already has one:

```bash
hbr config check .hbr
hbr config preview .hbr --repo harbor-demo
git add .hbr
git commit -m "Configure delivery"
git push origin HEAD:refs/heads/main
candidate=$(git rev-parse HEAD)
hbr config apply --repo harbor-demo --commit "$candidate"
hbr config status --repo harbor-demo --json
```

The push makes the commit available to the server. The explicit apply installs
its declarations, including the delivery Automation for future Events.
Inspect status even when the push succeeds.

## Check before applying

```bash
hbr config check .hbr
hbr config fmt .hbr --write
hbr config preview .hbr --repo harbor-demo
hbr config preview --repo harbor-demo --ref refs/heads/main
```

Local preview sends the selected directory's files, including uncommitted edits.
From the Repository root, `hbr config preview .` selects `.hbr` when it exists.
Ref and commit previews read Git content already on the server. Preview reports
creates, updates, deletes, adoption and conflicts without applying them.

Preview checks permission declarations when you hold `config.authority.preview`.
`Validation: skipped` means those checks remain outstanding. Ask a holder of that
permission to preview the same candidate before applying it.

## Recover blocked Configuration

Start with both delivery progress and the Automation's Runs:

```bash
hbr config status --repo harbor-demo --json
hbr runs ls --repo harbor-demo --automation apply_configs
hbr auto show --repo harbor-demo apply_configs
```

An `awaiting_approval` Run has not executed. Approval requires `automation.execute`
and retains the pinned source and Run limits; it does not lend the approver's permissions.
A failed Run has diagnostics;
an interrupted apply can have committed some work. Status describes delivery,
so it does not replace Run inspection.

[Configuration delivery and recovery](reference/configuration-delivery.md) covers
approval, exact source selection, pinned retries, partial delivery and permissions.

## Ownership

Each configurable resource is owned either by `.hbr` or by CLI/API, not both.

If `.hbr` declares a resource, the file is the source of truth for that whole
resource. Update it by changing the file and applying the committed candidate.
Removing the declaration removes or disables the file-managed resource
according to that resource's lifecycle rules.

Configuration leaves undeclared resources made by command alone.
Their absence from `.hbr` does not delete them.

When a declaration names an Image, Environment configuration, Automation,
Agent or concurrency rule made by command, Harbor adopts it automatically.
To adopt means to transfer ownership to Configuration while keeping the
resource ID. Harbor applies the declaration's settings and preserves earlier
Run references. Preview shows an `adopt` row in text and JSON. Harbor records
an [adoption Event](reference/events.md).
Declarations from another Configuration source remain ownership conflicts.

An adopted Automation can start without a Grant. Its Runs still require
permission for their operations; adoption does not grant access.

Removing an adopted declaration follows the same lifecycle rules as any other
declaration. Retained Runs, revisions or Environments can block Image removal.
Keep its declaration until those references are removed.

`hbr auto add <name> --config <path>` is different from `.hbr` apply: it reads
the same `.hbr` syntax, but the resulting Automation is CLI-managed. Later
commits that remove the file do not delete that CLI-managed Automation.

## Continue setup

- [Agents](agents.md): set up an Agent and give it work.
- [Automations](automations.md): choose Events and Actions.
- [Images and Environments](images-and-environments.md): define where work runs.
- [Sync and Mirror](sync-and-mirror.md): connect another Git server.
- [Server administration](operate/server-administration.md#browser-notifications):
  configure browser notifications and internal error reporting on the host.
