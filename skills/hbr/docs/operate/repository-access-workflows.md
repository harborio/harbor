# Repository inspection and management

A Repository is a Git repository that Harbor hosts, together with its Posts,
Automations and Configuration. Use this guide to choose permissions for inspecting,
configuring or executing its resources. A Policy names permissions; a Grant
assigns that Policy to an Identity or Group.

[Sign in](../authentication.md#sign-in-from-the-cli) before using Repository commands.
The examples select an existing Repository named `product`. Selection grants no
access. Administrator metadata grants no Repository permission, and a Run runtime
cannot cross its Repository boundary by selecting another name. Every request
checks current Group permissions and saved credential restrictions.

## Inspect resources

Start with these reads:

```bash
hbr repo show product
hbr config status --repo product
hbr config preview --repo product --ref refs/heads/main
hbr agents ls --repo product
hbr images ls --repo product
hbr sync ls --repo product
hbr agents threads ls --repo product
hbr retention preview --repo product
```

`git.read` permits Repository list/show, Git content inspection, clone/fetch,
Mirror list/status and Configuration status/preview. Preview does not apply
Configuration. These Configuration reads show local status and resource changes;
they withhold rejection diagnostics, installation permission inventory and foreign
delivery receipts. Requested permission-declaration validation also requires
`config.authority.preview`. Local `config check`, `config fmt` and
`config export-authority` need no remote permission.

Other reads require their own permissions. Without installation `config.read`,
they return these limited views:

| Permission | Visible information | Withheld information |
| --- | --- | --- |
| `agent.read` | Identity, name, display name, ownership, creation time | Prompts, models, Backend overrides, skills, metadata |
| `image.read` | Identity, name, ownership, timestamps | Sources, checkout, setup scripts, revision, provider and Secret data |
| `sync.read` | Identity, name, direction, enabled/Trigger state, ownership, timestamps | Remote URLs, credentials, refspecs in JSON and HTML |
| `thread.read` | Identity, Agent, Scope, status, generation, timestamps | Provider thread IDs, Configuration fingerprints |
| `retention.read` | Planning counts and byte totals | Detailed candidates, backing inventory, paths, diagnostics |

These responses report `configurationRedacted`; CLI details label Configuration
as redacted. Withheld fields do not mean the resource lacks Configuration.
Mirror remote URLs are also withheld from ordinary Repository and Run metadata.

Installation `config.read` reveals full Configuration, rejection diagnostics and
delivery receipts, plus complete Agent, Image, Sync target, thread, Automation
and concurrency settings. It does not replace the resource's read permission or
remove credential and Run runtime limits. New administrator Policies include it;
`repository.*` excludes it. Grant it only when installation-wide disclosure is intended.

[Automation viewing](../reference/automations.md) and [Run viewing](../reference/runs.md)
have independent permissions and disclosure rules.

### Resolve a name collision

For Repository API reads, an exact registered Repository name wins over resource
path segments such as `images`, `retention/preview` or `mirror/`. Harbor denies
an inaccessible exact Repository rather than exposing another Repository's resource.
When a resource URL collides, select its Repository by the opaque storage ID
from an authorized Repository record. This disambiguates the URL without granting access.

## Choose configuration and execution permissions

These resource permissions select a Repository, without an object selector.
Reading, changing and executing a resource are independent operations:

| Permission | Operation and limits |
| --- | --- |
| `agent.control` | Create or update Agents managed by command. |
| `image.control` | Create, update or remove unused Images managed by command. Does not build, pull or delete provider images. Reference protections remain enforced. |
| `sync.control` | Create or remove Sync targets managed by command. Binding a host Secret also requires `secret.use` for that exact Secret. |
| `sync.execute` | Enqueue an existing Sync target or refresh an existing Mirror. Does not grant Configuration visibility. |
| `thread.control` | Retire a thread, without granting thread visibility. |
| `automation.execute` | Dispatch an existing Automation. Does not grant viewing or Configuration changes. |
| `retention.execute` | Run destructive cleanup independently of preview and configuration control. Ownership, references, protection and current permissions still constrain deletion. |

Execution replies expose the Run ID and status without its payload. Inspecting
that Run requires independent Run permissions. Retention failures retain their
failure status while withholding host diagnostics. Harbor rechecks current
permissions before deletion and Image cleanup.

For example, with `image.control`, create and remove an unused Image:

```bash
hbr images add access-example --repo product --source ubuntu:24.04
hbr images rm access-example --repo product
```

This starts no Environment and pulls no container image.
For execution, choose an existing disposable Sync target named `staging` and
Automation named `smoke` whose effects you have reviewed:

```bash
hbr sync run staging --repo product
hbr auto run smoke --repo product
```

These commands enqueue work. Verify final status using the returned Run IDs;
queueing alone does not prove success. See [Sync and Mirror](../sync-and-mirror.md)
and [Automations](../automations.md) for complete resource setup and execution options.

Edit file-managed resources in their owning `.hbr` declarations. Ordinary control
permissions cannot override file ownership. Trusted file-source `agents.manage`,
`images.manage`, `automations.manage` and `environments.manage` authorize their
Configuration resources; they are not ordinary execution permissions.
A Git update alone does not apply Configuration. Follow
[Configuration validation and application](../configuration.md#recover-blocked-configuration)
to make a committed candidate effective.

## Give a Group selected access

Use [Repository roles](repository-roles.md) for standard reader, contributor or
maintainer access. For a narrower addition, create a dedicated Policy rather than
editing a shared Policy that other Grants already use.

This example adds only Image inspection and control. It excludes execution,
cleanup and installation-wide Configuration disclosure. An authorized
permission administrator runs it using a credential that permits the delegation.
The Group and Repository must already exist.

Save this complete declaration as `image-access.hbr`. Replace the example UUID
with `product`'s full storage UUID from its authorized Repository record:

```hbr
profile { version = "hbr-blocks/v2" }
policy product_images {
  actions = ["image.read", "image.control"]
  allow on repository {
    repository.id == "55555555-5555-4555-8555-555555555555"
  }
}
```

Create a host-owned Policy and assign it to the selected Group. Substitute its
full Group ID and the Policy ID returned by the first command:

```bash
hbr policies add product_images --config image-access.hbr
hbr grants add product_images_team \
  --policy policy-11111111-1111-4111-8111-111111111111 \
  --group group-22222222-2222-4222-8222-222222222222
```

Keep the returned Grant ID for removal. These commands omit `--repo` deliberately:
the Policy and Grant belong to the installation. They change no existing Policy,
Grant, membership or token. See [Policies and Grants](../reference/authority-declarations.md)
for delegation checks and typed selections.

## Verify access

Before using a new assignment on production data, use disposable Repositories
and a Group member's signed-in credential:

1. Run the intended reads and actions in the selected Repository. Check limited
   views with a reader; inspect full Configuration only with explicit `config.read`.
2. Verify denial in an unselected Repository. A reader must also be denied
   configuration changes, execution and cleanup without their separate permissions.
3. Try changing a file-managed resource. Expect refusal naming its owning declaration.
4. Remove the new Grant or membership. Verify that its access disappears without
   signing in again. Check independent Grants if access remains.
5. Stop disposable work and remove test resources through their supported commands.

Record the server revision, credential type, commands, results and cleanup.
Browser and live CLI sessions follow current account permissions. Scoped and
capability tokens also enforce their saved limits and do not widen when the
account gains permissions; their names do not identify session provenance.
Expired or revoked credentials fail authentication. Use
[credential selection](../authentication.md) when a saved limit excludes an
otherwise permitted operation. Existing Service accounts and credentials gain
no permissions automatically.

## Git and installation boundaries

Git branch creation, update, deletion and force require separate permissions;
force also checks ancestry. Tag creation, update and deletion are independent.
Branch post commands also require their Post permissions. Completion checks
merged history and uses a leased ref deletion. See [Branch posts](../branch-posts.md).
Bounded `git-write` credentials exclude force and deletion.

Repository and Mirror creation require installation `repository.create`;
[Repositories](../repositories.md) and Sync and Mirror describe their other checks.
Host Secrets, accounts and recovery, Groups, Policies, Grants, database and service
administration, provider inventory and sign-in, and Operator sockets have separate
permission or placement requirements. Repository access does not supply them.
Use `hbr help --json` for command placement and advisory availability; each
operation still checks its destination permissions.
