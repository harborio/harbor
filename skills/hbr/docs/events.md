# Events

An Event is a record that something happened in a Repository, such as a push,
a new Message or a finished Run. Use Events to choose when Harbor starts work
and to inspect what caused it.

An Automation names an Action and, optionally, the Events that start it.
Its Trigger names an Event type and the Conditions an Event must meet.
A Condition is a test on the fields of an Event.

## Choose an Event

From your Harbor checkout, inspect recent pushes:

```bash
hbr events ls --type repo_push --json
```

Copy an Event ID from the result and inspect its complete record:

```bash
hbr events show <event> --json
```

These commands read recorded Events. They do not start Runs. They require
repository-wide `event.read`, which exposes historical payloads, snapshots,
Message text and request metadata where recorded. Referenced objects can belong
to another Repository. Reading their current contents requires separate
permissions. Review the [Event access boundary](reference/events.md#ordinary-repository-access)
before granting access.

Choose a supported Event from the [Trigger reference](reference/automations.md#triggers).
Use its documented Condition paths rather than assuming every recorded JSON
field is a Condition path.

## Match it to work

Save this complete example as `test-main.hbr` outside your Configuration directory:

```hcl
profile { version = "hbr-blocks/v2" }
repo {
  image go_image { source = "golang:1.25" }

  automation test_main {
    trigger on repo_push {
      ref.name == "refs/heads/main"
    }
    action = command {
      environment = environment { image = go_image }
      command = ["go", "test", "./..."]
      timeout = 10m
    }
  }
}
```

The Trigger selects pushes to `main`. The Action runs tests against the pushed
commit. It omits `run_as`, so the command holds no permissions to operate on Harbor.

Check the file without installing or executing it:

```bash
hbr config check test-main.hbr
```

Every Condition in one Trigger must hold. Multiple Triggers are alternatives;
one Event starts at most one Run of the same Automation. Unknown paths and
incompatible Event types fail validation. The [Condition reference](reference/conditions.md)
owns the full language.

To install this work through review, put the declaration under `.hbr/`, preview
it and merge it as described in [Configuration](configuration.md).
Harbor evaluates recorded Events asynchronously and recovers unfinished work
after restart. Enabling or updating an Automation does not replay older Events.
Recording an Event alone does not prove a Run was queued.

## Start a Run for a new report

Harbor records `artifact_created` once for each new Artifact, including Run
outputs and replacements in a Post role. Linking to an existing Artifact
does not create another Event.

Save this example as `reports.hbr` outside your Configuration directory.

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image shell { source = "alpine:3.22" }

  automation reports {
    scope = artifact
    trigger on artifact_created {
      artifact.name == "report.txt"
    }
    action = command {
      environment = environment { image = shell }
      command = ["sh", "-c", "echo received $HBR_EVENT_TYPE $HBR_EVENT_ID"]
    }
  }
}
```

Run `hbr config check reports.hbr`. After you install the Configuration,
try these commands in the Repository.

```sh
printf 'private' > report.txt
hbr artifacts add report.txt --kind report
hbr events ls --type artifact_created --json
```

The Run prints `received artifact_created` and the Event ID. An upload named
`notes.txt` records an Event without starting this Automation.

The Event supplies `artifact.id`, `artifact.displayId`, `artifact.name` and
`artifact.sizeBytes`. A local Run adds `runId`. Harbor includes `automationId`
for a local Automation, even in a retained Environment without an active Run.
By default, an Automation skips Artifacts from its own Runs. The Event omits
file contents and upload metadata. Downloading the file requires `artifact.read`.

### Send an Artifact to another Repository

A Run can upload a directory to another Repository on the same server.

```sh
hbr artifacts add --repo harborio docs
```

The Run’s Identity needs `artifact.write` on the destination’s Artifact
namespace. Any Run Policy must also allow that destination. A
[Grant to a Repository](reference/authority-declarations.md) covers other
Runs acting as that Repository unless their Policies or other limits exclude it.

The destination stores the Artifact and records `artifact_created`. Matching
Runs wait for approval unless the uploader also has `automation.execute` on
the destination. That permission covers the whole Repository. The receiving
Run needs only local `artifact.read` to download the file.

The [Artifact](reference/artifacts.md) keeps its creator and records the source
Repository, Automation and Run IDs in `metadata.sourceRun`.
Harbor skips the local Run link and omits `runId` and `automationId` from
the Event payload.

## Start work when a Run saves a result

Save this example as `results.hbr`. The Condition selects one producer so
other Automations can save results without starting this consumer.

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image shell { source = "golang:1.25" }

  automation producer {
    action = command {
      environment = environment { image = shell }
      command = ["hbr", "result", "set", "--summary", "Report ready"]
    }
  }

  automation consumer {
    trigger on run_result_set {
      automation.name == "producer"
    }
    action = command {
      environment = environment { image = shell }
      command = ["sh", "-c", "echo received $HBR_EVENT_TYPE $HBR_EVENT_ID"]
    }
  }
}
```

Check the file with `hbr config check results.hbr`. After installing it in a
Repository with a commit on `main`, run `hbr auto run producer --follow`.
The consumer prints `received run_result_set` and the Event ID.

Harbor collects the command's result when the command exits. The Run can
still be running when Harbor records the Event. Use `run_completed` for
successful completion and `artifact_created` for a new file.

## Run work for new tags

This Automation prints the tagged commit for each new tag whose name starts
with `v`. Save it as `inspect-tag.hbr` to check it before installation:

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image git_image { source = "alpine/git:latest" }

  condition new_release_tag on ref_created {
    ref.name starts_with "refs/tags/v"
  }

  automation inspect_tag {
    trigger on ref_created { new_release_tag }
    action = command {
      environment = environment { image = git_image }
      command = ["git", "rev-parse", "HEAD"]
    }
  }
}
```

```bash
hbr config check inspect-tag.hbr
```

One unchanged Automation matches both `refs/tags/v1` and `refs/tags/v2` when
first pushed. Branch pushes, other tag names, tag updates and deletions do
not match. Use `"refs/tags/"` to select every tag name.
Use `ref_updated` or `ref_deleted` to respond to those ref changes.

The [Trigger reference](reference/automations.md#triggers) describes
ref lifecycle Events, annotated-tag checkout and non-commit-tag behavior.

## Follow a Run

A Run is one execution of an Automation. After a matching push, inspect it:

```bash
hbr runs ls
hbr runs show <run>
hbr runs logs <run>
```

Use the triggering Event and Automation in the Run details to connect the
cause to the result. The [Run reference](reference/runs.md) owns statuses,
results, Artifacts and inspection commands.

For follow-up work, `run_completed` selects successful `run_lifecycle` Events;
it does not select every terminal outcome. Save this complete, disabled example
as `notify-success.hbr`:

```hcl
profile { version = "hbr-blocks/v2" }
repo {
  policy notification_delivery {
    actions = ["webhook.deliver", "secret.use"]
    allow on webhook_destination {
      webhook_destination.repository.id == self.id
      webhook_destination.id == "https://receiver.example/hook"
    }
    allow on secret {
      secret.repository.id == self.id
      secret.id == "notification-key"
    }
  }
  automation notify_success {
    enabled = false
    run_as = repository
    policies = [notification_delivery]
    trigger on run_completed {
      run.type != "webhook.run"
    }
    action = webhook {
      url = "https://receiver.example/hook"
      secret = "notification-key"
    }
  }
}
```

Check it with `hbr config check notify-success.hbr`. The Condition excludes
webhook Runs, so delivery cannot select another delivery Run.
Before enabling it, replace the endpoint, provision the repository Secret and
prepare a receiver using the webhook reference below. Configuration preview
checks the declared permissions when authorized; local validation does not
prove live permission or delivery.

The Trigger reference owns all
[Run lifecycle selectors](reference/automations.md#triggers).
They preserve the canonical Event type and ID. Narrow observers to their
intended source so Automations do not repeatedly start one another.
By default, an Automation excludes Events caused by its own Runs.

## Receive a build report

An inbound source lets a Service account report an external Event to one
Repository. Start with submission alone. Harbor records the Event and holds
matching Runs for approval.

Create a [Service account](operate/server-administration.md#browser-invitations-and-service-accounts)
for your build system. Replace both UUIDs below with its full account ID.
The Grant uses the `user(...)` account selector. Only a Service account can
submit a report.

```hcl
profile { version = "hbr-blocks/v2" }
repo {
  inbound builds {
    sender = "200cbbd1-c447-4874-9eeb-647d519ed107"
  }
  policy send_builds {
    actions = ["event.submit"]
    allow on repository { repository.id == self.id }
  }
  grant reporter {
    policy = send_builds
    recipient = user("user-200cbbd1-c447-4874-9eeb-647d519ed107")
  }

  image build_image { source = "golang:1.25" }
  automation publish {
    trigger on external {
      source == "builds"
      data.result == "success"
    }
    action = command {
      environment = environment { image = build_image }
      command = ["echo", "Build succeeded"]
      timeout = 1m
    }
  }
}
```

Save this as `.hbr/build.hbr` in a disposable Repository with a commit on
`main`. Run `hbr config check .hbr` and apply the [Configuration](configuration.md).
Check `hbr config status` for pending permissions. Managing a source requires
Repository-wide `automations.manage`. The Grant also needs permission to
delegate `event.submit`.

Issue a [restricted token](authentication.md#personal-access-tokens) for
the Service account with only `event.submit` on this Repository.
Set `HARBOR` to the HTTPS origin and supply the token as `BUILD_TOKEN`
through the sender's secret store. For a Repository named `demo`, send the
report and inspect the Event with a separate account that holds `event.read`.

```sh
curl --fail-with-body -sS "$HARBOR/demo/events/inbound/builds.json" \
  -H "Authorization: Bearer $BUILD_TOKEN" \
  -H 'Content-Type: application/json' \
  --data '{"delivery":"b42","data":{"result":"success"}}'
hbr events ls --repo demo --type external --json
hbr runs ls --repo demo
```

Expect HTTP 201 with the Event ID and a Run in `awaiting_approval`.
Send `b43` with `data.result` set to `failure`. Harbor records it without starting
a Run. The [request reference](reference/events.md#submit-an-external-event)
covers limits and retries.

For automatic execution, grant the Service account `automation.execute`
separately and issue a token allowing both operations. Send a success with
a fresh delivery ID. The Run queues immediately. **This also allows manual
Runs of other Automations in the Repository.** The submission-only token
still requires approval and cannot start manual Runs.

Apply `enabled = false` inside `inbound builds` or remove the block and apply
Configuration to stop new submissions and retries. Revoke manual access
separately. Revoke the token to stop all use of that credential.

### Choose your own fields

Each sender chooses the fields in `data`. You can add fields without
changing the source declaration. A Trigger only needs Conditions for the
fields you want to match.

For example, an error tracker could send this report to an `errors` source.

```json
{"delivery":"e42","data":{"incident":{"severity":"error","issue":"E17"},"message":"Payment timed out"}}
```

Match `source == "errors"` and `data.incident.severity == "error"`.
A Slack adapter could send this message to a `slack` source instead.

```json
{"delivery":"m18","data":{"channel":"C123","thread":"1712.34","text":"Can someone check checkout?"}}
```

Match `source == "slack"` and `data.channel == "C123"`. For private
conversations, send only the IDs and let an authorized Run fetch the text.
Repository Event readers can see everything you send in `data`.

## Send metadata to another service

A webhook Action sends a metadata-only HTTPS callback without a workspace.
The [webhook reference](reference/webhook-automations.md) owns exact fields,
permissions, receiver authentication and delivery inspection.
Use `trigger on repo_push {}` in the example above for push notifications.

Generic callbacks use schema version 2. They identify the Event, Repository,
subject and causing Actor, with ref transition metadata when recorded.
They exclude payloads, snapshots, Message contents, request metadata and credentials.
A lifecycle selector still sends the canonical `eventType: "run_lifecycle"`.

Mention callbacks for `post_actor_mentioned` preserve schema version 1 and its
source and recipient metadata. They also require `post.read` on the source Post.
Both forms require permission to deliver to the destination and use the Secret.
Exporting generic metadata neither requires nor grants `event.read`.
A receiver fetching full Events or current objects uses its own permissions.

Inspect sanitized delivery attempts with `hbr runs show <run>`. A successful
configuration check proves the declaration is valid; a delivery attempt and
receiver acceptance establish delivery. Callbacks are at least once, without
ordering guarantees. Receivers must deduplicate by delivery ID.
HTTPS destinations must be public; redirects and private addresses are rejected.
Webhook Actions require an Event Trigger and reject scheduled or coalesced delivery.
