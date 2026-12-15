# Concurrency rules

Concurrency rules limit how many retained Automation Runs can execute at once.
Harbor evaluates them alongside Environment, Agent-thread, Sync, and host-wide
admission limits. A Run starts only when every required constraint has capacity.

Concurrency rules do not cancel, replace, or discard Runs. Use `schedule` to delay and collect Events before queueing.

Clients use `concurrency.read` to inspect capacity and `concurrency.configure`
to add, update, or retire named rules. Reads omit partition templates,
declaration paths, and Automation bindings. See
[Automations made by command](automation-configuration.md) for permission and
file-ownership boundaries.

## Configuration syntax

Share a named rule across Automations inside `repo {}`:

```hbr
repo {
  concurrency deploy_target {
    limit                  = 2
    partition_key_template = "{{ .Ref.Name }}"
  }
  automation publish  { concurrency = deploy_target }
  automation rollback { concurrency = deploy_target }
}
```

Declare an inline rule private to one durable Automation:

```hbr
repo {
  automation reconcile {
    concurrency = concurrency { limit = 1 }
  }
}
```

`limit` is required and must be positive. Without `partition_key_template`, one
pool covers the entire rule. A partitioned rule enforces `limit` independently
for each rendered partition.

Templates use the typed Automation Event context. Harbor validates every field
path against every Trigger type. Rendering must produce non-empty valid UTF-8,
contain no NUL bytes, and be at most 1,024 bytes. Use stable, non-secret
identifiers in templates and partition values.

## CLI

Manage named concurrency rules with `hbr concurrency`:

```bash
hbr concurrency add deploy-target --repo my-repo --limit 1 \
  --partition-key-template '{{ .Ref.Name }}'
hbr concurrency ls --repo my-repo
hbr concurrency show deploy-target --repo my-repo
hbr concurrency update deploy-target --repo my-repo --limit 2
hbr concurrency retire deploy-target --repo my-repo
```

Attach or detach a named rule on an Automation:

```bash
hbr auto add publish --repo my-repo --concurrency-rule deploy-target \
  --type command --environment release -- ./publish
hbr auto update publish --repo my-repo --concurrency-rule deploy-target
hbr auto update publish --repo my-repo --clear-concurrency
```

`hbr auto add --config` keeps both named and inline rules for the durable
Automation. `hbr auto run --config` accepts only inline rules because a snapshot
cannot modify a repository-wide resource.

Edit file-managed rules in `.hbr`. You cannot retire a named rule while an
Automation remains attached; detach or replace every reference first.

## API

Named rules use `/<repo>/concurrency-rules`:

- `POST /<repo>/concurrency-rules`: create a CLI-managed rule.
- `GET /<repo>/concurrency-rules.json`: list active named rules.
- `GET /<repo>/concurrency-rules/<name-or-id>.json`: show one rule.
- `POST /<repo>/concurrency-rules/<name-or-id>`: update mutable fields.
- `DELETE /<repo>/concurrency-rules/<name-or-id>`: retire an unattached rule.

Automation create and update requests attach a rule with `concurrencyRuleId`.
Updates detach a rule with `clearConcurrency`. Responses include identity, kind,
limit, template, ownership, and Automation references.

## Identity, updates, and recovery

A named rule's identity is the Repository ID plus its opaque rule ID. An inline
rule's identity is the Repository ID, the Automation ID, and its stable inline
slot. Names, limits, template text, Action definitions, and Automation revisions
do not change identity.

New Runs render the current template. Existing Runs keep their immutable
partition digest. Increasing a limit admits more work. Decreasing a limit does
not cancel active Runs; new claims wait until usage drops below the new limit.
Retries preserve the source digest. Queue repair and restart recovery rebuild
constraints without rerendering templates.

Foreign source-owned pools bind only Automations owned by the same source in
that target. Updates and removal block while outside-owner bindings exist.
Removal also blocks until nonterminal Runs, pending evaluations, and active
holders drain. Reintroducing the rule allocates a fresh ID without changing
existing Run snapshots.

## Manual Runs and diagnostics

When a template requires Event data absent from a manual Run, pass the rendered
value with `hbr auto run --concurrency-partition <value>`. Harbor rejects this
flag when no rule exists, the rule is unpartitioned, or the template can render
on its own. It is not an override or bypass.

Automation and rule detail views show identity, relationships, limit, and
template. Run detail shows rule kind and name, encoding version, current usage
and limit, and a short partition fingerprint. API responses can include the full
effective SHA-256 digest. Harbor never stores or returns the rendered partition
in Run or queue resources.
