# Secrets

A Secret is a named value that Harbor stores encrypted and supplies to a Run or
Sync target. Use one for credentials that your work needs. Configuration contains
its reference, never its value. Secret values and encryption keys stay out of Git
and Repository bundles.

## Choose an owner and check permissions

Choose a Repository Secret for work in one Repository. Choose a host Secret when
you intend to share a credential across Repositories. Each consumer still needs
permission to use it.

Management and use require separate permissions:

- `secret.control` permits creating, replacing, listing metadata and removing
  Secrets in the selected Repository. Standard maintainer Policies include it;
  reader and contributor Policies do not.
- `secret.host.control` permits managing host Secrets. Users and Agents can hold
  it; host management is not reserved for the Operator. New installations include
  it in the administrators Group's Policy. `repository.*` excludes it.
- `secret.use` permits a consumer to use a selected Secret. Management permission
  alone does not supply it.

New Repository defaults permit use of that Repository's Secrets. Host Secret use
requires a separate permission; `repository.*` does not supply it. An explicit
`secret.use` selection with no name restriction covers both owners within its
selected consuming Repositories. Exact permission for `repo:deploy-token` does
not permit `host:deploy-token`, or the reverse.
Existing customized Policies, disabled defaults, revoked Grants and credential
limits remain effective. An account label or sign-in does not bypass them.

For a refusal, follow its `hbr grants request` instructions. Ask a permission
holder to check the named operation, selected owner and credential limits.
A Grant request allows nothing until approved. Approval cannot create a missing
Secret or remove an existing credential limit. See
[Policies and Grants](reference/authority-declarations.md) for declarations and
[server administration](operate/server-administration.md) for managing access.

## Supply a value privately

Select the Repository explicitly for every management command. Omitting `--repo`
selects host Secrets, even from a Repository checkout.

Supply the value on stdin from your credential manager:

```sh
hbr secrets add deploy-token --repo product --kind opaque --value-stdin
```

This command reads stdin until EOF. Avoid putting the value in command arguments,
Git, Posts or logs. `--value-stdin` preserves exact bytes, including trailing
newlines. Choose `opaque` for arbitrary credential bytes; it does not validate
that the receiving service accepts them.

Inspect the metadata:

```sh
hbr secrets ls --repo product
hbr secrets show deploy-token --repo product --json
```

These commands return metadata, including the kind and revision. They never
return the value. There is no value-read endpoint.

## Select a Secret for work

Consumer references select the owner as well as the name:

| Reference | Selection |
| --- | --- |
| `deploy-token` or `repo:deploy-token` | The consuming Repository's Secret |
| `host:deploy-token` | The host Secret |

A missing Repository Secret never falls back to the host. Multiple owners can
use the same name. Another Repository's Secret cannot be selected by name or ID.

This complete Configuration selects a Repository Secret for a command Automation:

```hcl
profile { version = "hbr-blocks/v2" }
repo {
  agent publisher {
    prompt = "Publish the project."
  }
  image release_image { source = "debian:bookworm-slim" }
  environment release { image = release_image }
  policy publish_access {
    actions = ["git.read", "secret.use"]
    allow on repository { repository.id == self.id }
    allow on secret {
      secret.repository.id == self.id
      secret.id == "deploy-token"
    }
  }
  grant {
    agent = publisher
    policy = publish_access
  }
  automation publish {
    run_as = publisher
    trigger on repo_push { ref.name == "refs/heads/main" }
    action = command {
      environment = release
      command = ["./publish.sh"]
      secrets = { DEPLOY_TOKEN = "deploy-token" }
    }
  }
}
```

The Repository supplies `publish.sh`. The Grant gives the `publisher` Agent
permissions, bounded by the Repository grant. `run_as` selects that Agent's
Identity for execution. The command receives `DEPLOY_TOKEN` in its environment.

Configuring work and executing it are separate checks. Binding a host Secret to
an Automation, Environment Service or Sync target requires the configuring
Actor's `secret.use` and the resource's configuration permission. Execution
independently checks the acting Identity's current permission for the selected
Secret. Changing a reference or declaring a Grant cannot bypass those checks.

See [Automation Action fields](reference/automations.md#action),
[Service fields](reference/environments.md#workload-service-topology),
[Image fields](reference/images.md#definition) and
[Sync targets](sync-and-mirror.md#push-sync) for other consumers.

## Rotate or remove a Secret

Use a [`secret_changed` Trigger](reference/events.md#repository-secret-changes)
to start work when a Repository Secret changes.

Replace the value using the same name and kind, with the new value on stdin:

```sh
hbr secrets add deploy-token --repo product --kind opaque --value-stdin
hbr secrets show deploy-token --repo product --json
```

Replacement preserves the Secret ID and advances its revision atomically. Harbor
keeps only the active value; it never returns the previous value.

Queued work resolves the value when execution needs it. Webhook and sync retries
resolve it again for each attempt. Newly started or restarted Service workloads
receive the current value. A running Service retains its injected value until
its next start or deploy; Harbor does not mutate its process environment.

Remove a Secret when it is no longer needed:

```sh
hbr secrets rm deploy-token --repo product
```

Deletion or revocation of use permission blocks future resolution. Neither
recalls values already injected into a process. Revoke credentials at their
issuer when you need to stop their use outside Harbor.

## Choose how the credential reaches work

Environment injection exposes the credential to the consuming process. An
Agent can read credentials injected into its process; log redaction does not
prevent that access.

Webhook signing keeps the key inside Harbor. Coordinate signing-key rotation
with the receiver: Harbor retains one active key, and receiver overlap is
external coordination. See [webhook credentials](reference/webhook-automations.md).

For SSH, SCP and Git authentication inside an Environment, use the
[server-held SSH agent](operate/environment-ssh-agent.md) to keep private keys
out of the workload.

The [Secret reference](reference/secrets.md) owns exact commands, kinds,
metadata, APIs, permission checks, storage and audit details.
