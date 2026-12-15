# Branch posts

A Branch post tracks one branch from first push to merge. Use it to explain a
change, hand work to an Agent, inspect progress and record a stable comparison
for review. Git holds the code; the Post holds the conversation and evidence.

## Open or hand off a branch

From a checkout, publish the current branch and open its Post:

```bash
hbr branch open --push --title "Fix sync retry race" \
  -m "Prevent overlapping retries from losing a pending sync."
```

Opening requires a title and message body when creating a Post. If the Post
already exists, `open` adopts it and appends a Message only when you supply one.
Without `--push`, the remote branch must already match local `HEAD`.
Future pushes update the live branch view without another Harbor command.

To hand work off before a worker checkout exists, create a branch from its base
and assign its Post:

```bash
hbr branch open --name sync-retry-race --base refs/heads/main \
  --title "Fix sync retry race" --assign tug \
  -m "Prevent overlapping retries from losing a pending sync."
```

Use an Agent handle from your Repository. Add `--link resolves:<post-ref>` to
connect the change to a Task, or `--link relates_to:<post-ref>` for partial work.
`--name` creates a missing remote branch from the base, without publishing local
commits. It cannot be combined with `--push`.

Implicit branch commands use the current attached Git branch, including inside
managed Environments and Runs. Switching branches changes that target.
`HBR_WORKSPACE_REF` records the original runtime ref; it cannot substitute for
a missing checkout or detached `HEAD`. Explicit branch or Post targets take
precedence where the command accepts them.

Repository scope, runtime permissions and Git authorization still apply.
Switching branches cannot grant permission. `open` checks permissions before
publishing a ref or changing a Post. Follow your role and Repository policy
when accepting or handing off work; see [Agent workflows](agent-workflows.md).

## Inspect progress

Run these from the branch checkout:

```bash
hbr branch status
hbr branch show
hbr branch show --web
hbr branch ls --status open
```

`status` shows the Branch post and next suggested action. `show` prints its
conversation; `show --web` prints the review URL. Name the change in the title;
the Anchor records the branch ref.

Keep decisions and evidence in the branch conversation:

```bash
hbr branch comment -m "Retry regression passes; ready for the next review round."
```

Link relevant commits, Runs and [Artifacts](reference/artifacts.md). Resolve the
live ref to a commit before testing or acting on its contents, so evidence
identifies the revision it covers.

## Snapshot for review

A new Branch post shows the live branch with nothing pinned. Record an immutable
comparison when you want reviewers to assess a stable point:

```bash
hbr branch snapshot
```

The first snapshot records snapshot 1; later snapshots append numbered
comparisons. An existing snapshot's diff never changes. Reviewers can compare
snapshots to see changes between rounds. Later pushes move the live ref, while
recorded snapshots keep their captured comparisons.

A merge queue can use the latest snapshot head as its immutable shipping target.
It checks that the live branch still resolves to, or contains, that head.
A commit hash in a Message does not replace the snapshot target.

Repositories can use preflight to check the pushed head, Post metadata and latest
snapshot. See [snapshots, preflight and Artifact roles](agent-workflows.md#branch-snapshots-preflight-and-artifact-roles)
for the command sequence and target fields. The snapshot base commit is the
merge base, distinct from the observed destination tip. A changed comparison
needs a matching snapshot; destination movement alone does not change it.

Your Repository decides which reviews, Artifact roles, Tags and deployment
checks are required. Snapshotting or passing preflight grants no shipping
permission. Harbor's own shipping Tags and review policy are not requirements
for every Repository.

## Complete shipped work

After authorized shipment, inspect the completion plan before applying it:

```bash
hbr branch complete --dry-run --json
hbr branch complete
```

Completion fetches and checks that the remote branch tip is an ancestor of its
base. It uses the Post's recorded base, falling back to the Repository default;
`--base` explicitly overrides it. Verified ancestry keeps the commits reachable
when the public branch ref is deleted.

On success, completion removes active shipping Tags, closes only the Branch post
and deletes the source ref with an expected-head Git lease. `--keep-branch`
retains the public ref. Automation can pass `--expected-head <commit>` with a
full 40-character commit ID to bind completion to landing evidence. A moved
branch fails the check; deletion cannot remove a newer head.

Squash and rebase merges can leave the source tip outside the base's ancestry.
After verifying shipment separately, use:

```bash
hbr branch complete --force
```

Forced completion retains unverified source history. It does not delete a
non-ancestor ref. Replaying completion for a closed Post with an absent ref
requires its recorded or expected head to be contained in the base. An absent
non-ancestor ref fails because required history retention cannot be verified.

## Abandon or supersede work

Close a branch that no longer needs implementation:

```bash
hbr branch close
```

Closing makes no merge check. Harbor first preserves the current tip under
`refs/hbr/branch/<post-id>/close`, then closes the Post and deletes the public
ref by default. Use `--keep-branch` to retain that ref. Preservation and deletion
need their respective permissions; retention still requires permission to write
the private ref.

Deletion uses the preserved head as a lease and refuses a moved ref. A deletion
failure can leave a closed Post with a live branch; retrying closure keeps the
original preservation point. Inspect the Post and current remote ref before
retrying. The [closure reference](reference/posts.md#branch-closure-and-reconciliation)
covers protected refs, permission checks and recovery.

Neither closing nor completing a Branch post closes linked Tasks. Their owners
assess the result and close them independently, or retain them for follow-up.

## Manual commit Gates through Branch posts

A commit Gate records a decision on one commit. On a Branch post, the Gate rail
shows the live branch head. Use **Set gate** to pass, fail or reset it.
The form uses the displayed commit; the CLI resolves the current head when the
request arrives:

```sh
hbr gates pass Ship --post post-8f3a21bc
hbr gates show Ship --post post-8f3a21bc
```

The Gate must already exist and you need its `gate.set` or `gate.read` permission.
A new commit has its own Gate state. Previous evaluations stay on their commits;
returning to a previously evaluated commit shows its existing state. Posts that
name the same commit share its Gates. A Post Gate continues to belong to the Post.

Passing a Gate through a Post includes that Post as Event context. The decision
still belongs to the commit. Your Automations decide what a passed Gate starts.
