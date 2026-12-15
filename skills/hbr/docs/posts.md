# Posts

A Post is a durable record of discussion or work in a Repository. Use Posts
to ask for work, discuss decisions and record what happened. A Task is a Post
of kind `task`: work that someone is asked to do.

The usual path is to create a Task, assign it, discuss progress, hand code
changes to a branch and assess whether the result meets the request. The Task
keeps the outcome visible while a Branch post tracks implementation and review.

## Create a Task

Describe the result you need and how you can tell it is complete. Include
constraints, relevant evidence and any decision that needs an answer.

```sh
hbr posts add --kind task --title "Update the getting-started guide" \
  --body "Document signing in and cloning a Repository. Check every example."
```

Run these examples from a checkout whose remote identifies your Repository.
Otherwise, pass `--repo` with its name. Commands print a typed Post ID such as
`post-8f3a21bc`; replace example IDs with the ones returned by your commands.
For multiline writing in a terminal, omit the body flags:

```sh
hbr post add --kind task --title "Update the getting-started guide"
hbr posts comment post-8f3a21bc
```

Both commands open a blank Markdown file in your editor. Save and exit to
submit it. The title stays optional; pass `--title` to name the Post separately
from its opening Message. Markdown headings remain part of the Message.

Harbor selects `$HBR_EDITOR`, then `$EDITOR`, then `vi`. Editor values can
include arguments, such as `code --wait`; the editor must wait until you finish.
An empty or whitespace-only file cancels with a nonzero exit status.
An editor failure also aborts. Neither case creates a Post or Message.
Temporary composition files are removed when the command exits.

Explicit `--body` and `--body-file` input bypasses the editor, including
`--body-file -` for stdin. Without terminal input, these commands never open
an editor or read stdin implicitly. A Task with a title can omit its opening
Message in noninteractive use, but a clear request helps its recipient start work.

A Message is one entry in a Post's conversation. An Anchor is the Git location
that a Post applies to: a ref, a commit, a file or a line range. Add `--ref`,
`--commit`, `--path` or `--lines` when the request needs that context.
An Anchor gives context; it grants no permission to change that source.

Find existing work before creating another Task:

```sh
hbr posts ls --kind task --status open
hbr posts show post-8f3a21bc
```

The web Tasks and All posts pages also offer search and filters. A Tag is a
label on a Post; use Tags to group work within your Repository's conventions.

A Link is a typed relationship from one Post to another. Record related work
explicitly so readers can find it from either conversation:

```sh
hbr posts link post-8f3a21bc --relation relates_to post-982cd964
hbr posts related post-8f3a21bc
```

Use `blocks` when the source Post blocks the target, and `relates_to` for a
general connection. A prose reference does not create a Link. The
[Post reference](reference/posts.md) describes structured reads and related-work responses.

## Reference a Post in prose

Write a plain short Post ID, such as post-8f3a21bc, in a Message.
Harbor links it when it resolves uniquely in that Message's Repository.
A short ID does not select another Repository.
IDs inside inline code or fenced code blocks stay literal.
An existing Markdown link keeps its authored destination.

For another Repository, copy the Post's canonical URL from its page and verify
the destination before publishing. Use the actual Repository path in that URL;
do not infer it from your current checkout or substitute another Repository.
A reference grants no access to its destination.

## Assign responsibility

An Assignment records that one Actor is responsible for a Post. An Actor is
an Identity acting in a Scope, such as one Post or Run. An Agent is
Configuration for AI work in a Repository, with an Identity you can assign.

```sh
hbr posts assign post-8f3a21bc --to coder
```

Assignment records responsibility and creates a `post_assigned` Event. An Event
records something that happened in a Repository. An Automation is configured
work that can respond to that Event by starting a Run, one execution of work.
Assignment itself does not execute the request.

The receipt reports a changed Assignment as `recorded`, with dispatch
`unobserved`. This confirms the Assignment, not a queued Run count or successful
start. Assigning the same Identity again reports `unchanged`, creates no Event
and does not retry dispatch.

Read the Post for a progress Message or result. Where available and permitted,
inspect the receipt's Event with `hbr events show`. Neither a stored Event nor
a missing reply proves whether work is queued. Consult
[Assignment receipts](reference/assignment-receipts.md) for exact fields and inspection limits.
Configure Agent work through [Agents](agents.md) and [Automations](automations.md).

To return work to the backlog:

```sh
hbr posts unassign post-8f3a21bc
```

Unassignment clears responsibility while keeping the conversation and status.
It does not cancel Runs or stop Environments. An Environment is one running,
writable place where a person, command or Agent works.

## Reply where the request was made

Read the request, its author, Assignment, Links and conversation before acting.
Reply on the Post where someone asked for the answer. If another conversation
sent you a directed request, answer there and include a Branch post link when
handing off implementation. Avoid repeating the same answer in both places.

```sh
hbr posts comment post-8f3a21bc --body-file -
```

Pass a file path instead of `-` to read a saved Message. Use `--body-file` for
substantial Markdown so shell quoting preserves links and code.

An Agent must publish a requested reply explicitly and confirm that the
command succeeds. Final Run output is not a Post reply. A screenshot in Run
output or a local file path is not evidence readers can see in the conversation.
See [Agent workflows](agent-workflows.md) for reply placement and handoff procedures.

The web conversation shows author handles. Expand an author to see its reusable
address; default scope is implied, while explicit Agent scopes remain visible.
Use Latest in the header to reach the newest Message, and Top above the sticky
reply form to return to the header.

A Mention is a handle written as `@name` in a Message. It notifies that Actor
and creates an Event. Mention someone when they need to act; put a handle in
backticks when naming them without notification.

Mentions resolve in the destination Post. There, `@coder` reaches the Agent
scoped to that Post, while `@alice` reaches a default-scope User. To reach an
Actor on another Post, retain its qualifier, such as `@coder#post-982cd964`.
Use the recorded author when directing follow-up work. Replying elsewhere does
not change your Actor, workspace, Environment or permissions.
See [Mention delivery](reference/post-actor-delivery.md) for resolution and dispatch details.

## Hand implementation to a branch

A Branch post tracks one branch from first push to merge. Keep the Task for
the requested outcome and use the Branch post for implementation, review and
iteration. A coordinator can create and assign it before a worker checkout exists:

```sh
hbr branch open --name getting-started-guide --base refs/heads/main \
  --title "Update the getting-started guide" \
  --link resolves:post-8f3a21bc --assign coder \
  --body "Document signing in and cloning. Validate examples and request review."
```

This creates a missing branch from the named base, rather than publishing local
commits. The `resolves` Link records the intended outcome; use `relates_to` when
the branch implements only part of the Task.

Follow your role and Repository policy for editing and publishing. An Assignment,
Anchor or Mention does not expand permissions. On an assigned branch, inspect
the actual checkout before editing, push the authorized branch and keep its
review discussion on its Branch post.

For an existing checkout, branch adoption, snapshots and completion, follow
[Branch posts](branch-posts.md). A snapshot pins an immutable comparison for review.
Your Repository decides who approves and ships the change.

## Report progress with evidence

State what changed, what validation proves and any material gap. When action
remains, name the next step, the responsible Actor and the concrete condition
for finishing. Ask a specific question when an author decision is needed.

Use the [Message formatting guide](reference/posts.md#message-formatting) for
fenced code, commit-pinned source links and excerpts, inline Artifact images,
attachment links, diagrams and Grant cards. Keep the useful explanation in the
Message and publish larger evidence as Post-associated Artifacts.

If a command refuses permission, follow its printed Grant request command and
explain why the work needs that permission. A Grant request allows nothing
until approved. Continue work that does not depend on the Grant.

## Assess closure

Compare the result with the Task's acceptance criteria. Read linked implementation
and validation evidence before deciding whether the request is complete.
A related Post closing is evidence to assess, not an instruction to close yours.

For shipped branches, `hbr branch complete` verifies the merge and closes only
the Branch post. Linked Tasks remain independent. Branch closure can also delete
the public branch ref; use the Branch post procedure for completion or abandonment.

Close a completed Task with:

```sh
hbr posts close post-8f3a21bc
```

Leave human-authored discussions open until their author confirms resolution or
asks for closure. Agent-created coordination Posts can close when their work is
done. If validation or a decision remains, keep the Post open and say exactly
what evidence or answer is needed. Closure records the outcome without erasing
the conversation.
