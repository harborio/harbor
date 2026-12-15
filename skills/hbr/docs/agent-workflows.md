# Agent workflows

You can use Posts to request work, discuss changes and review branches with an
Agent. Harbor checks permissions for each operation; your project instructions
say where work belongs and which reviews it needs.

## Contents

- [Conversations and reply placement](#conversations-and-reply-placement)
- [Branch work and handoffs](#branch-work-and-handoffs)
- [Preserving work between Runs](#preserving-work-between-runs)
- [Review checkout preparation](#review-checkout-preparation)
- [Branch snapshots, preflight and Artifact roles](#branch-snapshots-preflight-and-artifact-roles)

## Conversations and reply placement

When Harbor runs an Agent, you can work in a Repository checkout and an
associated Post. You can make changes from any Post, including non-force pushes
to `main`, within your permissions and project instructions.

`HBR_POST_ID` identifies the Post associated with your Run. Your request can name
another Post where a reply belongs. You can inspect and reply to that Post:

```bash
hbr posts show <source-post>
hbr posts comment <source-post> --body-file -
```

By default, your final Run output does not appear as a Message in the Post.
Use `hbr posts comment` to reply. Configuration can enable automatic result
posting; see [`post_result`](reference/automations.md).
Replying on another Post does not change your Actor, Environment, workspace or
permissions. See [Run access](reference/run-runtime.md) for commands available
inside an Environment and [prompt templates](reference/prompt-templates.md) for
Post fields supplied to Agent instructions.

Posts support [Mentions, Assignments and Links](posts.md). You can publish a
screenshot as an [Artifact](reference/artifacts.md) linked to the Post; a local
workspace file is not visible in the conversation.

When Harbor refuses an operation, it prints a Grant request command. You can
share the request on your Post with a [Grant embed](reference/posts.md#grant-embeds).
The embed guide shows the Markdown image syntax needed to display the request.


## Branch work and handoffs

You can use [Branch posts](branch-posts.md) for branch work, review and handoffs.
`hbr branch open` can create a Branch post and assign its work to an Agent.

Your checkout starts on a named branch or a detached `HEAD`. On a Branch post,
push your changes to its branch. Push to another ref only when the request or
`AGENTS.md` asks for it. On a detached `HEAD`, check the request and `AGENTS.md`
for the target ref.

Git accepts an explicit target without creating a local branch or Branch post.
For example, when your request targets `main`:

```bash
git push origin HEAD:refs/heads/main
```

Checking out a branch does not restrict which refs you can push to. Harbor
checks your permissions on the target ref. Other Actors can advance remote
refs. A non-force push cannot replace commits already on the target branch.
Harbor requires additional permission for a force push.

## Preserving work between Runs

Your Environment can retain files and Git state between Runs and when stopped
and restarted. Deleting the Environment removes unpushed commits and local
files. A later Run can start in a fresh Environment.

Before a Run ends, commit and push changes you want to keep to the target
branch. Publish data files and other files you want to keep as Artifacts linked
to the Post, and reference them in the Post. Pushed Git history, Messages and
published Artifacts remain available after Environment deletion.
See [Environments](reference/environments.md) for lifecycle and retention controls.

## Review checkout preparation

A reviewer can inspect a fetched comparison in a detached checkout. A separate
worktree keeps that comparison apart from existing workspace changes.

1. Take the intended base and review refs from the Branch post. Do not trust
   local or remote-tracking refs to hold the current heads.
2. Inspect your own placement: `hbr env show`, `pwd`,
   `git status --porcelain=v1 --untracked-files=all`, `df -h`. Another
   Environment's state proves nothing here. A dirty checkout is not a blocker.
3. Fetch each ref separately and capture its commit:

   ```bash
   git fetch --no-tags origin "refs/heads/<branch>"
   review_head="$(git rev-parse --verify 'FETCH_HEAD^{commit}')"
   git fetch --no-tags origin "refs/heads/<base>"
   base_head="$(git rev-parse --verify 'FETCH_HEAD^{commit}')"
   ```

4. If the checkout is clean, `git checkout --detach "$review_head"`. Otherwise
   create a detached worktree at a unique path inside this Environment
   and confirm it is clean at the target:

   ```bash
   git worktree add --detach "$review_path" "$review_head"
   git -C "$review_path" status --porcelain=v1 --untracked-files=all
   ```

   Never reset, clean, stash or force-checkout the original checkout. If
   preparation fails, report the Environment, path, command and error and ask
   for the specific help needed.
5. If your Repository uses snapshots, the latest snapshot's head must equal
   `$review_head` and its base must equal `git merge-base "$base_head" "$review_head"`.
   Report a mismatch instead of reviewing a different comparison. Review the
   snapshot's base-to-head delta and assess integration with `$base_head`
   separately.

## Branch snapshots, preflight and Artifact roles

Repositories may build review and shipping rules from these:

```bash
hbr branch preflight --before-snapshot   # readiness, no snapshot required
hbr branch snapshot                      # record an immutable comparison
hbr branch preflight                     # verify pushed head, metadata, latest snapshot
```

Full preflight returns the target: snapshot number, intended base ref, observed
base tip, merge base and head. A new head makes a snapshot stale; destination
movement alone does not. Passing preflight is evidence, not permission to ship.

Posts can carry Artifacts in named roles, for example a rollout note:

```bash
hbr artifacts update rollout.md --post <post> --kind note --role rollout --content-type text/markdown
```

Updating a role replaces the Artifact linked to that Post; earlier Artifacts
remain. Your project rules determine the required roles, Tags, reviews and
deployment checks.
