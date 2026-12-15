# Sync and Mirror

A Sync target is another Git server that Harbor pushes a Repository's refs to.
A Mirror is a Repository that Harbor keeps as a read-only copy of a repository
hosted elsewhere. Choose push Sync when you work in Harbor and publish elsewhere.
Choose a Mirror when the upstream repository remains the source of changes.

Both use built-in Automations: configured work that creates Runs you can inspect.
They do not provide two-way synchronization.

## Push Sync

Start with an existing Harbor Repository named `product` and an upstream
repository you can push to. Replace the example GitHub URL with yours.

### Supply credentials privately

For an HTTPS GitHub remote, supply a Repository Secret through stdin:

```bash
hbr secrets add github --repo product --kind github-token --value-stdin
hbr secrets show github --repo product --json
```

The first command reads until EOF. Supply the token from your credential manager;
keep its value out of Git, Posts, URLs and logs. The second command returns
metadata, never the value.

[Secrets](secrets.md) covers private input, rotation, owner selection and
permissions. Use `host:github` to select a shared host Secret explicitly;
`github` selects only the consuming Repository's Secret.

### Declare the target

Save this Configuration as `.hbr/sync.hbr`. Reuse an existing
`hbr-blocks/v2` profile elsewhere in `.hbr`; include the profile line below only
when the tree has none.

```hcl
profile { version = "hbr-blocks/v2" }
repo {
  sync github {
    remote = "https://github.com/example/product.git"
    credential = github
    trigger on repo_push
    refspec {
      source = "refs/heads/main"
      dest = "refs/heads/main"
      force = false
    }
  }
}
```

Check and preview from the Repository checkout:

```bash
hbr config check .hbr
hbr config preview .hbr --repo product
```

Commit and push the file through your Repository's review process, then follow
[Configuration](configuration.md) to apply that committed candidate. Preview does
not make it effective. Change file-managed targets through Configuration.

For a target managed by command instead, use this alternative to the declaration:

```bash
hbr sync add github --repo product \
  --remote https://github.com/example/product.git --secret github \
  --trigger repo_push --push-ref refs/heads/main:refs/heads/main
```

Creating, replacing or removing a target requires `sync.control`. Running it
requires `sync.execute`. Selecting a host Secret also checks the configuring
Actor's `secret.use`; execution independently checks current Secret permissions.
Automatic push Sync uses the Repository grant for its selected
credential. Manual execution retains the caller's limits. Configuration grants
no extra permissions by itself.

### Choose refs and when to push

The example pushes only `main`. Add a `refspec` for each additional mapping.
With `force = false`, Git rejects non-fast-forward updates. Set `force = true`
only when overwriting the destination's history is intended.

A `repo_push` Trigger queues a Run when a configured source ref changes.
Matching uses exact source ref names; wildcard mappings do not select individual
changed refs for this Trigger. The Run records the triggering updates, but pushes
source refs as they exist when Git executes.

Deleting a source ref does not delete its destination. A matching deletion can
queue a Run, which fails because the source ref no longer exists. Handle remote
ref deletion separately under the destination server's permissions.

Omit `trigger on repo_push` for manual-only work. A manual Run pushes all configured
mappings. Sync targets support manual and `repo_push` triggering, without a timer
schedule in their declaration.

```bash
hbr sync show github --repo product
hbr sync run github --repo product
hbr automations show github --repo product
hbr runs ls --repo product
```

A queued Run is not proof that the destination changed. Inspect its final status
and verify the destination refs before depending on the published result.

## Mirror refresh

Create a Mirror of a public upstream:

```bash
hbr repo mirror https://github.com/example/upstream.git --name upstream
hbr repo mirror status upstream
hbr repo mirror ls
```

Creation requires installation `repository.create`. Replacing an existing Mirror
also requires `sync.control` on that Repository. The initial refresh requires
`sync.execute`; use `--no-refresh` to create without queueing it.

Refresh fetches upstream branches and tags into Harbor, allowing upstream history
rewrites. It does not prune refs removed upstream. The Mirror rejects ordinary
Git pushes; change the upstream repository, then refresh:

```bash
hbr repo mirror refresh upstream
hbr automations show upstream --repo upstream
hbr runs ls --repo upstream
```

Creation queues an initial refresh unless you select `--no-refresh`. Later refreshes
are manual; creating a Mirror does not establish periodic polling. Mirror creation
is a Repository command, rather than a `sync` declaration in Configuration.
The Mirror command has no Secret-selection flag; the HTTPS Secret example above
configures push Sync, not Mirror authentication.

## Inspect results and recover

Use the Run ID printed by the command or selected from `hbr runs ls` in place
of `run-d9e433ed`:

```bash
hbr runs show run-d9e433ed
hbr runs logs run-d9e433ed
hbr runs retry run-d9e433ed
```

These commands select a Run by ID, including Mirror Runs. Read the failure
before retrying:

- For authentication failures, check the selected Secret's metadata and upstream
  access. Rotate its value privately, then retry. Push Sync resolves the current
  value on each attempt.
- For permission refusals, follow the refusal's Grant request instructions.
  Approval must precede retry; it cannot remove existing credential limits.
- For a non-fast-forward rejection, reconcile the destination history or explicitly
  authorize a forced mapping. Reapply changed Configuration and start a new Run.
- If a target changes or is disabled after queueing, inspect its current settings
  before starting a new Run. Retry cannot authorize a changed target selection.
- For a missing source ref, correct the mapping or restore the intended source,
  then start a new Run. Retry does not recreate a deleted ref.
- For network or upstream outages, restore connectivity before retrying.

Use [Run inspection](reference/runs.md) for statuses and retry behavior,
[Sync target fields](reference/automations.md#sync-target-declaration) for exact fields and commands, and
[The `.hbr` language](reference/hbr-blocks.md) for declaration syntax. Discover exact target
command flags with `hbr sync add --help` and Mirror flags with
`hbr repo mirror --help`.
