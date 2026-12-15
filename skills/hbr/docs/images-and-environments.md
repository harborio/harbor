# Images and Environments

An Image supplies the starting state for work: a container source, checkout
location and setup script. An Environment is the running, writable place where
you, a command or an Agent works. Prepare an Image once, then start separate
Environments for the work that needs it.

## Choose an Image

Choose a container source with the tools your project needs. Harbor supports
Docker images with glibc, Git and an SSH client, such as `golang:1.25`.
An Image name selects a Harbor resource; a source such as `golang:1.25` selects
the external container image.

For a quick start from your Repository checkout:

```bash
hbr images add go --source golang:1.25
hbr env start --image go --ref main
```

Adding an Image records its definition without pulling, running setup or
publishing a revision. Keep shared setup in Configuration so your team can
review it.

## Declare shared preparation

An Environment configuration declares the Image, Services, Endpoints and
retention for an Environment. A Service is a supporting process, such as a
database, that runs beside it.

For a Go Repository with a `go.mod`, save this script as `.hbr/setup`:

```sh
#!/bin/sh
set -eu
go mod download
```

Save this complete Configuration as `.hbr/environments.hbr`:

```hbr
profile { version = "hbr-blocks/v2" }
repo {
  image go_dev {
    source = "golang:1.25"
    checkout { path = "/workspaces/{{ .Name }}" }
    setup = file("./setup")
  }

  environment development {
    image = go_dev
  }
}
```

If your `.hbr` directory already selects the profile, keep that selection only
once. `file("./setup")` captures the script beside the declaration, including
its required shebang. Write setup so it can run repeatedly.

Check the files before committing:

```bash
hbr config check .hbr
```

Follow [Configuration](configuration.md#check-before-applying) to preview and
apply the committed declarations. A push alone does not apply Configuration.
An Automation can select the named configuration with `--environment development`,
or own an inline configuration through `--image go_dev`;
see [Automations](automations.md).

## Start and resume work

After applying the declaration, start from its named configuration:

```bash
environment=$(hbr env start development --ref main)
hbr env show "$environment"
hbr env connect "$environment"
```

Start prints the realized Environment handle. Both a named configuration and
`--image` create a new Environment; omit `--ref` to use the Repository default
branch. To stop and resume the same Environment, keep its handle:

```bash
hbr env stop "$environment"
hbr env start "$environment"
```

Resume preserves existing writable state. It does not fetch, reset the checkout,
select a newer Image revision or rerun setup. Automation reuse also attaches to
existing state when its configuration, Actor, Scope and permissions match.
Sharing an Image or configuration does not share a workspace, Identity,
Services or permissions.

Choose a memorable alias when creating an Environment:

```bash
hbr env start development --ref main --alias staging
hbr env connect staging
```

Aliases are Repository-scoped and set the container hostname. Changing one
requires exporting needed data and recreating the Environment. Use distinct
configuration names and aliases; existing Environment lookup takes precedence.
See [alias rules](reference/environments.md#instance-aliases).

## Reuse prepared Images

An Image revision is a prepared, immutable build of an Image. New Environments
prefer the newest successful compatible revision. Without one, Harbor starts
from the source and checks out the requested ref: a slower cold start.

Publish from a trusted ref with an `image_publish` Automation. A compatible
revision published from `main` can seed a feature branch. New Environments
reconcile the requested checkout and run the selected Image setup even after
reusing preparation. Publication does not replace existing writable state.
See [publication](reference/images.md#publication) for the Action and permission
contract, and [revision compatibility](reference/images.md#revision-provenance-and-compatibility)
for selection rules.

## Changing an Image source

Change file-managed Images in their owning declarations. For a CLI-managed
Image, `hbr images update go --source golang:1.25-bookworm` preserves its identity and
revision history. New Environments use the updated definition; existing ones
keep their recorded image and state. `hbr images rm go` only removes an unused
CLI-managed definition and never deletes Docker images. See
[update and removal restrictions](reference/images.md#updating-and-removing-cli-managed-images).

Use the [Environment status guide](reference/environments.md#what-each-environment-status-allows)
for lifecycle actions and the [Environment reference](reference/environments.md)
for Services, retention and Endpoints.

## SSH authentication

Use an [Environment SSH agent](operate/environment-ssh-agent.md) for SSH, SCP
and Git access with keys held in Harbor Secrets. The guide includes named and
inline Configuration, permission requirements and a complete example.
