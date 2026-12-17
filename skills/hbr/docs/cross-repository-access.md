# Share access between Repositories

A Grant gives a recipient the permissions in a Policy. Use one when a Run
needs to work in another Repository, for example to report a failed test
or deliver an Artifact.

- **Give access directly** when you already know the recipient and hold
  the permissions yourself.
- **Request access** when a Run encounters a refusal or needs temporary
  access. Someone who holds all the requested permissions can approve them
  together.
- **Offer access through Configuration** when the Repository that owns
  the resources wants to maintain an ongoing collaboration. Review changes
  to the Grant alongside the rest of its Configuration.

## Choose who gets access

Give access to the receiving Repository. Its maintainers choose which
Agents and Automations can use it. Any unrestricted Run with
`run_as = repository` in that Repository can use
the Grant. To let a local Agent use those permissions, give the Agent
its own Grant in [Configuration](configuration.md).

An Automation's [Run permissions](reference/automations.md) can narrow
access. Set `policies` to the Policies the Run needs. Omitting the list
allows the selected Identity's permissions. An empty list allows no Harbor
operations. For example, a Run with `run_as = repository` and
`policies = []` still cannot read Posts after its Repository receives
`post.read`. A Run acting as an Agent uses the Agent's own Grants.
A Run acting as the caller stays within its local Repository.

## Share access to Posts

Suppose integration tests in `client` report failures in `service`.
The tests need to create a Post, check existing reports, add a comment
and assign the Post for investigation.

### Group related permissions in one Policy

In `service`, define a Policy for all four actions. If you already have a
suitable Policy, skip to the request or offer below.

Run `hbr repo show service --verbose`. In `.hbr/access.hbr`, replace both
example UUIDs with the full ID of `service`. Keep the `repo-` prefixes.

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  policy contributor {
    actions = ["post.read", "post.create", "post.comment", "post.assign"]
    allow on post {
      post.repository.id == "repo-fef497e8-bace-4ba8-9df9-18da64402f29"
    }
    allow on repository {
      repository.id == "repo-fef497e8-bace-4ba8-9df9-18da64402f29"
    }
  }
}
```

Creation checks the Repository. The other actions check the Post. The
explicit ID keeps both selections on `service` when `client` requests
the Policy. In a request for a Repository, `self.id` would select the
recipient, `client`.

A Policy alone gives no access. Choose **one** of the following paths.

### Give access by command

If you hold all four permissions, use the full Policy ID from
`hbr policies show contributor --repo service --verbose`. Someone who can
inspect the Policy can also give you its ID.

```sh
hbr grants add report-failures --recipient-repo client \
  --policy policy-61176c46-0983-4710-a089-585db0760c6c
```

For a single permission, you can skip the Policy lookup. For example,
this command shares comment access on one Post. Use its full ID.

```sh
hbr grants add discuss-failure --recipient-repo client \
  --operation post.comment --target-repo service --object "$post"
```

You can revoke your direct Grant with `hbr grants revoke discuss-failure`.

### Request the Policy from the client Repository

First, apply the Policy in `service`. Someone who can inspect it can
share the full Policy ID from this command.

```sh
hbr policies show contributor --repo service --verbose
```

From a Run acting as `client`, replace the example UUID with that Policy
ID. One request covers all four actions. For temporary access, add
`--expires-at` with a UTC timestamp. Requests have no default expiry.

```sh
hbr grants request report-failures --recipient-repo client \
  --policy policy-61176c46-0983-4710-a089-585db0760c6c \
  --reason 'Report integration failures'
```

For a single action, you can [request it directly](reference/authority-declarations.md#requesting-a-grant)
with `--operation` and `--target-repo`.

A person or Agent with all four permissions in `service` can inspect the
request. Check the recipient, Policy, targets and expiry. Use the Grant ID
from the list if names overlap.

```sh
hbr grants ls --requested
hbr grants show report-failures
```

If the request matches the intended access, approve it.

```sh
hbr grants approve report-failures --reason 'Report integration failures'
```

### Offer the Policy from the service Repository

In `service`, add this Grant inside the same `repo` block as the Policy.
Replace the UUID with the full ID from `hbr repo show client --verbose`.

```hbr
grant client {
  policy = contributor
  recipient = repository("repo-8b3679ba-3534-489f-b74d-d2fc44e8a196")
}
```

Harbor checks all four permissions against the `service` Repository when
you preview or apply the Grant. Your own access cannot fill a gap. The
same check applies when you change the Grant or its Policy. Removing
the author's personal access leaves the Repository's Grant in place.
For direct Grants and approvals, removing the issuer's supporting access
also stops the recipient from using it.

```sh
hbr config check .hbr
hbr config preview .hbr --repo service
```

If preview skips permissions, have someone with `config.authority.preview`
repeat it. Review and commit the file, then follow the
[Configuration delivery process](reference/configuration-delivery.md).
The Grant takes effect when `service` applies the change.

### Check access and stop sharing

From the same `client` Run, create a Post. Use the returned ID for
`post` and replace `triage` with an Agent handle in `service`.

```sh
hbr posts add --repo service --title Timeout --body 'Health check timed out'
post=post-12345678
hbr posts show --repo service "$post"
hbr posts comment --repo service "$post" --body 'Reproduced on retry'
hbr posts assign --repo service "$post" --to triage
```

Closing the Post requires a separate permission, `post.lifecycle`.
An Assignment records responsibility. A matching Automation can still
wait for approval if the caller lacks `automation.execute`.

If Harbor refuses an action, compare the operation and target in the
refusal with the Grant and the Run's Identity and Policies. For
`external_approval_required`, check what `service` holds and any recipient
or resource limits. Narrow the offer or obtain the missing permission.

- For the approved request, a Grant administrator can run
  `hbr grants revoke report-failures` to revoke all four permissions.
- For the offer, remove the Grant in `service` and apply the change.

Revocation or expiry of a supporting Grant also removes the access it
supplied. Retry from the same Run. If access remains, check for another
Grant covering the action.

## Deliver an Artifact to another Repository

A Run can upload files directly to the Repository that will use them.
For example, a Run in `build` produces test reports and sends them to
`analysis`. The receiving Repository owns the Artifact and decides when
to process it.

### Allow uploads in the receiving Repository

In `analysis`, apply this Configuration with the full ID of `build`.
Here `self.id` selects `analysis` because the offer uses its own
Repository permissions.

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  policy incoming {
    actions = ["artifact.write"]
    allow on artifact { artifact.repository.id == self.id }
  }
  grant reports {
    policy = incoming
    recipient = repository("repo-8b3679ba-3534-489f-b74d-d2fc44e8a196")
  }
}
```

### Upload from the sending Repository

From a Run acting as `build`, upload a file or directory by path.

```sh
hbr artifacts add --repo analysis reports
```

To limit an Automation to this upload permission, use the full ID of
`analysis` in its Policy. In `build`, use an available Image and a
workspace containing the `reports` directory.

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  policy publish {
    actions = ["artifact.write"]
    allow on artifact {
      artifact.repository.id == "repo-fef497e8-bace-4ba8-9df9-18da64402f29"
    }
  }
  image base { source = "base:test" }
  environment build { image = base }
  automation publish_reports {
    enabled = true
    run_as = repository
    policies = [publish]
    action = command {
      environment = build
      command = ["hbr", "artifacts", "add", "--repo", "analysis", "reports"]
    }
  }
}
```

### Choose when to process the Artifact

The upload records the source Run and raises an `artifact_created` Event
in `analysis`. Write access alone gives no read access. Give the receiving
Run `artifact.read` in `analysis` and check the creator before using the files.

- **On a schedule**, use a [scheduled Trigger](reference/automations.md#recurring-checks)
  in `analysis` to check for new Artifacts, for example every 15 minutes.
  Track which Artifacts you have processed. The sender needs only
  `artifact.write`.
- **On arrival**, trigger on `artifact_created`. The Run can wait for
  approval even though the upload succeeded. Granting the sender
  `automation.execute` in `analysis` allows [automatic dispatch](events.md)
  across **all Automations in that Repository**. Choose this only if the
  sender should have that access.
