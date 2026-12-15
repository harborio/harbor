# Repositories

A Repository is a Git repository that Harbor hosts, together with its Posts,
Automations and Configuration. Create one for new code, clone one to work
locally, or connect a checkout you already have.

[Sign in](authentication.md#sign-in-from-the-cli) to your Harbor installation
before using these examples. Creation requires `repository.create`; access to
the new Repository follows installation defaults and current Grants. Creation
does not grant Operator access. See [creation permissions and defaults](reference/authentication.md#repository-creation)
for credential limits and existing-installation setup.

## Create and connect a Repository

From a directory outside any Git worktree, create a Repository and clone it:

```bash
hbr repo add my-project
cd my-project
```

Harbor creates an initial commit with starter Configuration. The command clones
into `my-project`. From outside a worktree, use this alternative to choose
another destination:

```bash
hbr repo add my-project ./work/my-project
```

The destination must not exist, even as an empty directory. Harbor checks it
before creating the Repository, so a local collision leaves no new Repository
on the server. `repo create` is an alias for `repo add`.

To create only the Repository, without cloning or connecting a checkout:

```bash
hbr repo add my-project --skip-clone
```

Do not pass a destination with `--skip-clone`. In Operator mode, creation skips
the clone by default; see [local installation](operate/local-installation.md#invocation-selection).

### Connect an existing checkout

For a checkout with its own commits, create an empty Repository to receive its
history. Run these commands from that checkout, with a local `main` branch:

```bash
hbr repo add my-project --empty
git remote -v
git push -u hbr main
```

Inside a Git worktree, `repo add` adds the new Repository's Git URL as the
`hbr` remote. It preserves existing remotes, including `origin`. An existing
`hbr` remote makes the command fail before the server request. Inspect that
remote before deciding how to connect; the command never replaces it.

A destination argument is invalid inside a worktree. `--empty` omits the initial
commit and starter Configuration, so your first push supplies the history.
Pushing requires permission to update the target ref.

If Git fails after creation, the error says the Repository was created.
Inspect it and the local remotes before retrying; creation is already complete.

## Clone by Repository name

To work on a Repository that already exists, clone it instead of creating it:

```bash
hbr repo clone my-project
cd my-project
```

Or choose a destination that does not exist:

```bash
hbr repo clone my-project ./work/my-project
```

Use the Repository name shown by `hbr repo ls`. The commands derive the Git URL
from the selected Harbor installation and append `.git` without duplicating an
existing suffix. Names such as `team/my-project` keep their path in the URL;
the default local directory is `my-project`.

Cloning uses your Git access. For plain `git pull` and `git push`, follow
[Git authentication](authentication.md#use-your-cli-sign-in-for-git).

## Inspect and troubleshoot

List accessible Repositories and inspect one by name:

```bash
hbr repo ls
hbr repo show my-project
```

Inside a checkout, omit the name to inspect its Repository:

```bash
hbr repo show
```

Outside a Run, Harbor matches fetch and push remotes against your selected
installation.
If none match, or they identify different Repositories, pass the name explicitly.
For commands with a Repository selection flag, select it directly:

```bash
hbr posts ls --repo my-project
```

Selection does not grant access. Inside a Run, access remains limited to its
Repository; another name cannot cross that boundary. See
[Runtime access](reference/run-runtime.md) for the exact limits.

For a clone or push returning `404 Not Found`, check the name, list access and
the `<repo-name>.git` URL suffix. Check your selected installation with
`hbr auth status`; see [connection selection](operate/local-installation.md#invocation-selection).
If those match, ask the Operator to confirm the installation store.

## Start Repository Configuration

Configuration is the `.hbr` files that declare a Repository's Agents, Images,
Environments, Automations, Sync targets and permissions. For a Repository without
`.hbr`, run this at its checkout root:

```bash
hbr repo init
hbr config check .hbr
```

The command writes the same starter Configuration used for a new Repository,
including Tug's Agent, prompt files and executable `.hbr/setup` script.
It refuses to overwrite an existing `.hbr` file or directory. Customize the
files and follow [Configuration](configuration.md) to review and apply them.

If creation reports pending Configuration, inspect it:

```bash
hbr config status --repo my-project
```

The Repository and its Git content remain available. Follow
[Configuration validation and application](configuration.md#recover-blocked-configuration)
to inspect permissions and apply the Configuration.

## Remove and restore a Repository

Removal takes a Repository offline while retaining its name and data.
For removal and restore, use the Repository name or full storage ID.
Only inspection accepts an abbreviated storage ID. If a name matches another
Repository's full storage ID, Harbor refuses removal and restore. Run
`hbr repo lifecycle` and choose a name or ID that identifies only your target.

```bash
hbr repo remove my-project
hbr repo lifecycle my-project
```

If the Repository database is unavailable, Harbor refuses to start removal
and leaves the Repository active. For a new Repository, wait for creation to
finish before retrying. For an existing Repository, check the database first.

Once removal starts, Harbor blocks Git, content access and new work before
cancelling outstanding Runs. It stops Environments and Services, withdraws
Endpoints, and waits for Repository activity to finish. Harbor reports
`removed` only after it verifies shutdown. Removal retains Posts, Artifacts,
Run history and Environment data.

If shutdown fails or the request is interrupted, the Repository stays
`removing` and access stays blocked. Inspect its progress with `repo lifecycle`,
resolve the reported failure, and retry `repo remove`. Restore requires verified
removal.

```bash
hbr repo restore my-project
```

Restore exposes retained data under the same name and identity. Environments
and Services stay stopped. A lost Environment stays lost. Cancelled Runs remain
cancelled. Start new work explicitly when you are ready.

If Harbor cannot open the retained database or verify shutdown, the Repository
stays removed. Recover the original database or resolve the reported shutdown
problem before retrying restore.

Normal Repository listings hide offline Repositories. `hbr repo lifecycle`
lists the lifecycle records you may inspect, including offline records.
`--json` returns the name, storage identity, state, revision and progress.

The operations require `repository.remove`, `repository.restore` and
`repository.lifecycle.read`, respectively, for the target Repository. Ordinary
content read or write permissions do not supply these rights. Credential limits
apply independently of current Grants.

Removal affects this Harbor installation. Backups, local clones and external
copies retain their own lifecycle. Removal does not delete retained data.

## Permanently purge a removed Repository

Purge releases the name and permanently deletes the retained data. You need
`repository.purge` for both preview and deletion. Complete `hbr repo remove`
first. There is no force option.

```bash
hbr repo purge my-project --dry-run
```

Use an unambiguous name or full storage ID. Check the installation ID,
Repository name, storage ID and deletion scope. Copy the complete value
shown after `--confirm`. Scripts can read `confirmation` from
`--dry-run --json`.

```bash
hbr repo purge my-project --confirm '<confirmation>'
```

Harbor deletes Git data, the Repository database, Posts, Artifacts, Runs,
logs, queue entries, Environment workspaces, Services and their storage.
It removes the Repository's Secrets, credentials, permission records and
other owned records on the host. Harbor keeps a hash of the retired storage ID
so a new Repository cannot inherit its permissions. Shared resources, audit history
and provider images remain. Purge does not erase backups, local clones,
external mirrors or copies sent to other systems. Manage those copies
separately.

Once deletion starts, the Repository stays offline and you cannot restore it.
If deletion stops, inspect `hbr repo lifecycle my-project`, resolve the reported
problem and repeat the dry run. Use the new confirmation to resume. Each
confirmation applies only to the lifecycle revision you inspected.
