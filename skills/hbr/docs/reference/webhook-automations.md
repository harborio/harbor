# Native webhook Automations

A `webhook` Action sends a metadata-only HTTPS callback for any supported
Event Trigger. It creates a `webhook.run` Run without an Image, Environment,
checkout, or recipient impersonation. Harbor rejects scheduled or coalesced
delivery, workspace fields, Agent fields, and directed execution on webhook
Automations. Every webhook Automation requires a Trigger.

## Repository configuration and host approval

This disabled example shows a webhook Automation for Mentions. Replace the
example endpoint and Identity selectors with approved values. For a host
Identity, both its installation ID and ID are required. A Repository Identity
requires its owning Repository ID. A handle is not an Identity selector.

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  agent webhook_sender {
    prompt = "Deliver webhook notifications."
  }
  policy mention_delivery {
    actions = ["post.read", "webhook.deliver", "secret.use"]
    allow on post { post.repository.id == self.id }
    allow on webhook_destination {
      webhook_destination.repository.id == self.id
      webhook_destination.id == "https://receiver.example/hook"
    }
    allow on secret {
      secret.repository.id == self.id
      secret.id == "mention-signing-key"
    }
  }
  grant {
    agent = webhook_sender
    policy = mention_delivery
  }
  automation mention_notifications {
    enabled = false
    scope = "event"
    run_as = webhook_sender
    trigger on post_actor_mentioned {
      mentionedActor.identity.owner == "host"
      mentionedActor.identity.installationId == "INSTALLATION_ID"
      mentionedActor.identity.id == "IDENTITY_ID"
      mentionedActor.actorRef.scope.kind == "default"
    }
    action = webhook {
      url = "https://receiver.example/hook"
      secret = "mention-signing-key"
    }
  }
}
```

The Agent supplies the delivery Identity. The Grant assigns `mention_delivery`
to that Agent, and `run_as` selects it for the webhook Action. The mentioned
Actor only selects matching Events; it supplies no delivery permissions.

Run `hbr config check .hbr` and preview the branch before merging. Default
Repository permissions allow webhook delivery to any destination and use of any
named host Secret. Declare the exact URL and Secret once; no separate approval
is needed under those defaults. Select a Repository Secret with a bare name or
`repo:<name>`, or a host Secret with `host:<name>`. There is no fallback
between them. A declaration may name a Secret before you store its value, but
the value must exist at delivery time. This grants no general Secret-read API
permission.

An administrator can restrict Repository permissions. On a restricted
installation, Configuration apply creates Grant requests for missing
permissions. `hbr config status` lists each waiting Grant request. A holder of
the permission approves it with `hbr grants approve <grant>`. Independent
declarations apply while dependent ones remain refused.

For a hosted receiver using a static header (such as Dualla), set
`mode = "secret_header"`, `header = "Authorization"`, and
`secret = "host:dualla-mention-key"` on the Action. Match
`secret.id == "host:dualla-mention-key"` in the Policy. Provision the complete
`Authorization` header value separately from Configuration:

```bash
read -rs -p 'Complete Authorization header value: ' HBR_SECRET_VALUE
printf '\n'
export HBR_SECRET_VALUE
hbr secrets add dualla-mention-key --kind webhook-header --operator
unset HBR_SECRET_VALUE
```

This enters the value without echo and keeps it out of arguments, logs, and
`.hbr` files. Pass the same private `--socket` flag when administering a
nondefault installation.

After provisioning the Secret and preparing the receiver, set `enabled = true`
in the declaration and merge it. Confirm `hbr config status` reports the
candidate as `Completed` with `Status: applied`. If a candidate failed for
missing permissions, reconciliation retries it after approval without another
edit. Trigger a matching Mention and inspect its Run attempts to verify
delivery. See [Configuration](../configuration.md) for reconciliation and
[Secrets](../secrets.md) for Secret provisioning.

Source Post reads and Configuration management must remain permitted. Keep
Secret creation under Operator control. Harbor needs no inbound port. A
receiver that fetches details needs its own network access and API Grants.

The Automation API accepts `type: "webhook"` and
`webhook: {"url": "https://receiver.example/hook", "secret": "mention-signing-key"}`,
with optional `mode` and `header` fields. You can also submit this Action with
`hbr automations add --config <file>`, though `.hbr` Configuration is preferred
because it declares the Agent and its Grant together. Webhook Automations have
no eventless `automations run` or ad hoc configuration-run command. Use
`hbr runs retry` for explicit redelivery.

## Authentication and network policy

`mode = "hmac_sha256"` is the default. Every attempt sends:

- `Content-Type: application/json` and `X-Harbor-Delivery` with the delivery
  UUID.
- `X-Harbor-Key-ID` with the Secret reference and `X-Harbor-Timestamp` with
  decimal Unix seconds.
- `X-Harbor-Signature: v1=<lowercase hex HMAC-SHA256>`.

The signed input is `timestamp + "." + deliveryId + "." + rawBody`. Verify the
exact received bytes, compare signatures in constant time, enforce a clock
tolerance (such as five minutes), and deduplicate by delivery ID. Look up the
Secret by key ID. Rotate the Harbor Secret value after the receiver accepts the
new key, keeping the old verifier during transition. Retries keep the body
bytes and delivery ID while generating fresh timestamps and signatures.

A hosted receiver can explicitly select static header authentication:

```hbr
action = webhook {
  url = "https://receiver.example/hook"
  mode = "secret_header"
  secret = "hosted-sender-key"
  header = "Authorization"
}
```

The Secret holds the entire header value, including any `Bearer ` prefix. This
mode provides possession-based sender authentication without a payload
signature or replay protection, and never falls back from HMAC automatically.
Harbor rejects routing, hop-by-hop, cookie, and Harbor-reserved headers. URLs
cannot include userinfo, query strings, or fragments. Harbor never stores
expanded credentials, response bodies or headers, or raw network errors in Runs
or logs.

HTTPS requires normal certificate and hostname verification with TLS 1.2 or
newer. Each connection resolves all DNS addresses, rejects mixed public and
private answers, and dials vetted addresses directly. Harbor blocks loopback,
private, link-local, metadata, reserved, and other non-public addresses, with
no private-address exception. Harbor ignores proxy environment variables and
treats redirects as terminal failures. Endpoint permissions and current enabled
or canceled state are checked before Secret use and again at connection
boundaries. Revocation cannot retract bytes already sent by an in-flight
request.

## Event metadata payload v2

Events other than `post_actor_mentioned` send `schemaVersion: 2`. The JSON
object contains:

- `installationId`, `deliveryId`, `automationId`, and originating `runId`.
- Canonical `eventId`, `eventType`, `eventVersion`, and `eventTime`.
- `repository: {id, name}` and `subject: {type, id}` from the recorded Event.
- `causingActor` (the recorded typed Actor reference) and `causedBy` (the
  causing account Identity, or `null` when none is recorded). Both record
  provenance independently of the delivery Identity.
- `ref: {name, oldOid, newOid}` when the Event records a ref transition.
  Creation or deletion may have an empty old or new object ID.

The envelope omits recorded payloads, Actor and subject snapshots, Message
contents, request metadata, and credentials. Sending requires `webhook.deliver`
for the exact destination and `secret.use` for the selected Secret. It does not
require or grant `event.read`. To read complete Event contents, the receiver
uses its own [Event access](events.md#ordinary-repository-access).

For example, use `trigger on repo_push {}` to receive ref-change metadata. A
`run_completed` selector delivers the canonical `eventType: "run_lifecycle"`;
it does not rename the Event. Add a Condition on `run.type` or another field so
callbacks do not trigger on their own delivery Runs.

## Mention metadata payload v1

`post_actor_mentioned` uses `schemaVersion: 1` and also requires `post.read`
for the source Post.

The JSON object contains:

- `schemaVersion: 1`, installation ID, stable delivery UUID, Automation ID, and
  originating Run ID.
- Event UUID, Event type, and timestamp.
- `repository: {id, name}`, with the name captured when delivery is created.
- `source: {postId, messageId, revisionId, occurrenceId, url}`. The
  `occurrenceId` is the canonical Event UUID; `revisionId` identifies the
  introducing mutation; `url` is the relative canonical Post URL on Harbor.
- `causedBy`, the causing account Identity or `null` when none is recorded.
- Full typed `causingActor` and `mentionedActor` references, including
  qualified Identity ownership and Actor Scope. `recipientPostId` is separate
  from the source Post when the recipient has Post Scope.

The payload contains no titles, excerpts, Message bodies, credentials, or API
tokens. Retries keep the exact bytes even after source edits or Repository
renames. Fetch current details using values from the payload:

```bash
hbr posts show "$post_id" --repo "$repo_name"
```

Pass `source.postId` and `repository.name`; never evaluate a callback-supplied
command string. The full Post UUID works directly with `hbr`. Reads use the
receiver's own Grants and reflect later edits or deletion.

## Delivery, retries and inspection

Harbor persists delivery intent as a Run before any network I/O. One Automation
and canonical Event create one original Run across Configuration revisions and
restarts. Enabling or updating Configuration does not replay older Events. For
Mentions, copy edits keep the same canonical occurrence; removing and
reintroducing a Mention creates a new occurrence and delivery.

A Run makes at most ten claimed attempts within 24 hours of creation, with a
ten-second request timeout. Retry delay starts at 30 seconds with stable
per-delivery 80-100% jitter, doubles on each retry, and caps at one hour. A
`Retry-After` header can lengthen that delay up to one hour and within the
remaining window. Transport, DNS resolution, and connection errors, plus HTTP
408, 429, and 5xx responses, are retryable. Other responses, including
redirects, are terminal; 2xx counts as accepted. Permission denials end with
non-retryable `destination_blocked` or `authority_denied` outcomes. Missing
Secrets are terminal. A crash can consume an attempt without completing an HTTP
request.

Queued retries release worker and admission capacity. Webhook delivery enforces
a shared four-attempt concurrency limit and one active attempt per exact
endpoint. Host admission limits and configured Automation concurrency rules
also apply. Pending deliveries use the durable Run queue; inspect and cancel
backlogs with standard Run commands. Runs, pinned payloads, and bounded attempt
histories follow configured Run retention. There is no separate notification
inbox, and deduplication lasts only as long as the retained Run and Event
dispatch history.

The stored Run payload encodes `body` as base64 to preserve exact JSON bytes;
the HTTP request sends the decoded JSON bytes. Attempt `retryAfter` values use
nanoseconds, and `nextAttemptAt` uses an RFC3339 timestamp.

`hbr runs show <run>` displays sanitized attempt metadata. `--json` includes
the delivery ID, attempt timestamps, HTTP status, reason, and next attempt
time. `hbr runs cancel <run>` stops future attempts. Disabling or removing an
Automation, or revoking endpoint or Secret permissions, stops further sending.
Mention delivery also checks source Post access. Each delivery pins its
endpoint and authentication mode; editing the Automation does not redirect an
existing occurrence. Secret values resolve fresh on each attempt under current
permissions, so rotation takes effect immediately.

Automatic retries stay inside one Run. `hbr runs retry <run>` creates a linked
retry Run, records the caller through the retry Event, and reuses the original
delivery UUID, metadata bytes, and endpoint with a fresh retry window. The
payload's `runId` still identifies the originating delivery; the retry Run has
its own ID and `retryOfRunId`.

Delivery is at least once, with no ordering guarantee. Receiver acceptance
before a timeout or crash can cause duplicates. Persist delivery-ID
deduplication on the receiver before acknowledging the callback.
