# Local OCI publication retention

An `oci_publish` Automation builds and publishes one local container image on
the Docker daemon. Use separate Automations for independent release channels.
Retention is opt-in:

```hbr
repo {
  automation publish {
    trigger on repo_push { ref.name == "refs/heads/main" }
    action = oci_publish {
      dockerfile = "Dockerfile"
      tags = ["example:latest", "example:{{ .Commit.Short }}"]
      retention { keep = 2 }
      checkout { commit = event.commit }
    }
  }
}
```

An empty `retention {}` keeps the default of two distinct successful image
config digests. `keep` must be a positive integer. Omitting `retention`
disables cleanup. The Automation API exposes nullable `retentionKeep`: supply a
positive count on create, or `0` on update to disable retention. Change
file-managed Automations in their `.hbr` Configuration.

Run `hbr retention preview` to inspect publication status and proposed tag
actions, then `hbr retention run` to execute them. The `retention {}` Action
invokes the same cleanup path, including in delayed or scheduled Runs. Configure
a retention Automation or an Operator timer to run another pass after the grace
period expires. Previewing never starts a grace period or changes records.

## Ownership contract

Enabling retention grants the Automation exclusive management of its configured
tags. All Harbor OCI publishers on the installation share daemon-wide locking
and durable exact-name claims, including publishers without retention. Disabling
retention, deleting the Automation, or publishing identical content from another
Repository does not release a managed claim. Publication reserves rendered names
before building and rejects conflicting claims before building or modifying
public tags.

Harbor normalizes names with Docker reference parsing before deduplication,
claims, promotion, and cleanup. For example, `demo:latest`,
`library/demo:latest`, and `docker.io/library/demo:latest` all resolve to
`docker.io/library/demo:latest`. Changing spelling cannot transfer ownership or
cause a duplicate build to remove its current alias. Explicit tags are required.

One Harbor installation must coordinate managed names on a Docker daemon.
External writers, including other Harbor installations, must not modify those
names concurrently. Shared aliases are unsupported. Harbor never adopts
untracked images or matches tags by prefix.

Each successful publication gets a unique canonical reference:

```text
hbr.local/<repository>/oci-<automation>:pub-<publication UUID>
```

A rebuild of the same commit never overwrites its predecessor's canonical
reference. The Run result's `localReference` holds the published reference.
Configured aliases still move on each build, including a commit alias rebuilt
with changed output.

## Publishing an Image from a branch

Use `checkout { ref = "refs/heads/main" }` to follow a trusted branch.
For builds with aliases, Harbor checks the branch before building and before
promotion. If the branch has moved, the Run fails and leaves the aliases alone.
Use an explicit commit checkout to publish a historical build.

To prepare an Image, set its source to a build alias. Trigger
`image_publish` on `run_completed` for the build Automation and select the
same branch with `checkout.ref`. Harbor rejects the completion if the Image
source no longer matches an alias from that build. Otherwise, Harbor pins
the build commit and Docker image ID. If the alias changes during
preparation, Harbor discards the result.
Branch-based Image publication also checks the branch before preparation and
before saving the revision.

## Publication lifecycle

Harbor stores publication records and daemon-wide tag claims in the host
database rather than individual Repository databases, so one claim applies
across all Repositories on the daemon. Publication records have no foreign key
to Runs: deleting a Run or removing a Repository does not erase publication
evidence or release tag claims. Back up the host database alongside Repository
backups to preserve publication ownership.

Publication follows four steps:

1. Harbor reserves the target names and records `building` before invoking
   Docker. It builds under a fresh `stage-<publication UUID>` tag and rejects
   duplicate unique references. Build reservations do not replace an existing
   alias assignment.
2. Harbor inspects the staged digest and records `pending` along with all
   assignment intents in one transaction before modifying any public tag.
3. Under the daemon lock, Harbor rechecks the daemon identity and staged digest,
   promotes the exact target names, and saves `completed` only after every
   promotion succeeds.
4. Harbor removes the redundant staging tag after durable completion. If that
   removal fails, Harbor retains its exact-name evidence for a later retention
   retry.

An ordinary build failure records `failed` along with staging digest evidence
when available. It never updates the retained set or changes public aliases. A
crash, inspection failure, or partial promotion leaves the publication in
`building` or `pending`, which blocks further publication and cleanup for that
Automation until an Operator reconciles it. Once Harbor records `completed`,
the publication stands even if writing the final Run log or result fails.

## Retained generations and duplicates

For each Automation, Harbor retains the newest `completed` publication for each
of the newest `keep` distinct image config digests. `failed` and `pending`
attempts do not count. When a publication falls outside the retained set, Harbor
records its `outsideAt` timestamp. Deletion becomes eligible one hour later. A
policy change observed during a retention pass starts a fresh one-hour grace
period. Returning to the retained set clears `outsideAt`.

For example, given digests `A`, `B`, `B` with `keep = 2`, Harbor retains `A`
and the newest `B`. The older `B`'s canonical reference and unique aliases
expire after one hour, while moving aliases stay on the newest `B`. A later `C`
retains `C` and `B` and starts `A`'s grace window at `C`'s completion, not at
`A`'s build time.

Before deleting any tag, retention holds the publication daemon lock and checks
the live policy, retained set, usable retained canonical references, pending
state, tag claim, daemon identity, and tag digest. A policy change detected
mid-pass defers deletion to the next pass. Harbor removes only the exact owned
tag name. It never deletes by image ID, forces removal, deletes containers, or
prunes builder cache.

Each tag action records one outcome:

| Outcome | Meaning |
| --- | --- |
| `removed` | Harbor deleted the owned tag. |
| `absent` | The tag was already absent on the daemon. |
| `skipped` | The tag was repointed or its ownership moved. |
| `blocked` | Deletion could not proceed, such as a container conflict or daemon mismatch. |

Resolved outcomes (`removed`, `absent`, `skipped`) are durable and are not
rechecked against Docker on later passes. Blocked actions retry on later passes
without repeating resolved actions. Unknown and repointed tags remain untouched.
Disabling retention, disabling the Automation, or removing the Automation
preserves remaining publications for manual retirement.

Preview and execution JSON output include `ociPublications`. The CLI and
retention Run report show these records separately from byte-based resource
inventories because untagging is a logical reference removal and does not prove
physically reclaimed bytes.

## Diagnostics and manual repair

A mismatched or unavailable Docker daemon blocks deletion. Restore access to the
recorded daemon; never rewrite daemon identity to target a different daemon.
When a container blocks tag removal, manage that container's lifecycle manually
and rerun retention; Harbor does not force untagging or remove containers.

To repair an interrupted promotion (`building` or `pending`):

1. Pause the publishing Automation and its retention Automation. Stop the Harbor
   server and back up the host database before editing records.
2. Find the publication ID and exact tag names in retention preview evidence or
   the host database publication ledger. Run `docker image inspect <exact-name>`
   on the recorded daemon and compare image IDs against the interrupted attempt
   and previous `completed` canonical references.
3. Restore intended aliases from verified `completed` canonical references, or
   manually remove the interrupted attempt's exact tags. Leave any unknown or
   repointed tag untouched, and avoid broad pruning or forced image removal.
4. Update the interrupted publication record and its tag claims transactionally
   in the host database: mark verified assignments `completed`, or mark a
   retired attempt `failed` with terminal outcomes for its tags. Never mark an
   ambiguous attempt `completed` just to clear a block. Restart Harbor and check
   `hbr retention preview` before re-enabling the Automation.

Persistent tag claims require manual retirement before transferring an alias to
another Automation. Keep backups and Docker inspection evidence during repair.

Untracked images already on the daemon are not enrolled automatically and
require Operator cleanup. Configure the Docker daemon's own garbage collection
for builder cache; Harbor retention never modifies daemon settings or prunes
shared cache.

If a stored claim contains a noncanonical tag name, Harbor fails closed with a
`legacy reference` diagnostic. Stop publication and retention, back up the host
database, and reconcile equivalent tag names and assignments against verified
Docker evidence before restarting. Never pick a winner among conflicting
publishers or delete one spelling assuming it is a separate Docker tag.
