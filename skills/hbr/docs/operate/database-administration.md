# Database administration

Harbor stores server state in SQLite databases. Use `hbr admin db` on the
server host to inspect, verify, back up and maintain them. These commands need
OS access to the files and are unavailable inside a Run.

## Files and selectors

Harbor uses two database locations:

- The host database, `<repo-path>/hbr.db`, holds the Repository registry,
  Runs, Run logs and encrypted Secret records.
- Each Repository database lives at `<repo-path>/<storage-id>/hbr.db`,
  beside its bundle, and holds that Repository's metadata.

A Repository is a Git repository that Harbor hosts, together with its Posts,
Automations and configuration. See [local installation](local-installation.md)
for server storage and key paths.

Database commands default to the host database under the current directory.
Unlike server startup, they do not default to the platform's installation
state directory. Set `--repo-path` (`-p`) to your server's actual store.
If the server uses `--db-path`, pass that same path to database commands.

Choose one selector:

| Selector | Target |
|---|---|
| None | Host database |
| `--all` | Host database and every Repository database in its registry |
| `--repo team/demo` | Repository database resolved through the registry |
| `--path /srv/hbr/repos/storage-id/hbr.db` | One SQLite file directly |

`--all`, `--repo` and `--path` are mutually exclusive. `--repo-path` supplies
the store layout; `--db-path` overrides its host database, including the
registry used by `--all` and `--repo`. Direct `--path` selection ignores both
location options. Use it when registry discovery is unavailable.

## Inspect and verify

Set the paths once in a shell on the server host. This example uses a custom
host database; change both paths to match your installation:

```bash
repo_path=/srv/hbr/repos
host_db=/srv/hbr/state/host.db
db() { hbr admin db "$@" --repo-path "$repo_path" --db-path "$host_db"; }

db status --all
db verify --all
db status --repo team/demo
db migrations --repo team/demo
db migrate --dry-run --all
```

`status` shows paths, sizes, migration versions, pending migrations, WAL mode,
foreign key settings and the latest discovered backup. Read each result for
errors. `verify` exits with an error if any selected database fails a check.
It checks opening, SQLite integrity, settings, supported migration versions,
and required tables and indexes.

Startup applies pending migrations automatically. Before migrating an existing
file-backed database, Harbor creates a consistent SQLite backup. Empty new
databases do not receive pre-migration backups. `hbr` refuses to migrate a
database whose schema is newer than the binary supports; use a compatible binary.

## Back up and maintain

Continue in the same shell. Create backups before an upgrade or maintenance:

```bash
db backup --all
db backups --all
# Print complete paths without deleting files.
db backups prune --all --keep 0
```

Backup tables can shorten long paths. The retention preview above prints
complete paths without deleting files. SQLite's online backup
operation produces a consistent snapshot of each database. Separate database
backups do not establish one shared point in time across the installation.
Keep the matching Secret encryption key and other installation files for
recovery; a database backup alone is not a complete installation backup.

For coordinated recovery, stop the server and other writers before taking the
backups. Keep them stopped during explicit migration or file replacement.
Use your installation's service manager to stop and restart Harbor.

With writers stopped, apply pending migrations and checkpoint WAL files:

```bash
db migrate --all
db checkpoint --all
db status --all
db verify --all
```

For an upgrade, install the chosen binary while the server is stopped, then run
these checks with that binary. Restart only after verification succeeds.
A checkpoint transfers WAL contents into the database file; it does not replace
a backup. To maintain one Repository, replace `--all` with `--repo team/demo`.

## Rehearse recovery and retain backups

Verify a backup before relying on it. Set `backup` to an exact path printed by
`db backups prune --all --keep 0`. Copy it to a disposable directory, then
verify it:

```bash
backup=/srv/hbr/state/host.host.20261202T060000.000000000Z.backup.db
restore_dir=$(mktemp -d)
cp -- "$backup" "$restore_dir/hbr.db"
hbr admin db status --path "$restore_dir/hbr.db"
hbr admin db verify --path "$restore_dir/hbr.db"
rm -r -- "$restore_dir"
```

Use a binary compatible with the backup's schema. This checks the copied
database, not full service recovery. Before replacing installation files, stop
all writers and preserve the current database and its `-wal` and `-shm` files
together. Never pair a restored database with WAL files from another state.

Preview backup retention in the shell where you defined `db`:

```bash
db backups prune --repo team/demo --keep 10
db backups prune --older-than 30d
```

These commands print matching backups without deleting files. Inspect them, then
repeat the intended command with `--force` to delete those backups.
