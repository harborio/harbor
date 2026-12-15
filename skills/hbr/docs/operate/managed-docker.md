# Managed Docker for an Agent Environment

Managed Docker runs a private Docker daemon as a Service beside an Agent
Environment. Use this guide to enable Docker in Repository Configuration, work
safely with bind mounts and reach published container ports.

## Enable Docker

Docker access is opt-in Repository Configuration. When a Task asks whether
Docker is available or asks to enable it, inspect the Repository's `.hbr`
Configuration and locate the Environment configuration used by the Agent
Automation. The built-in Repository template defines Tug's Environment
configuration in `.hbr/tug.hbr`; other Repositories may organize their
Configuration differently. If the Environment configuration does not declare
the Service, explain that enabling Docker requires a reviewed Configuration
change. From a Post that is not a Branch post, create or use a linked Branch
post; do not edit or commit from the Task Run.

Add this Service to the Environment configuration used by the Agent Automation:

```hcl
service docker {
  id = "docker"
  kind = docker {
    mode = privileged
    storage = "30GiB"
  }
}
```

Validate the branch Configuration before handoff:

```bash
hbr config check .hbr
hbr config preview --repo my-project --ref refs/heads/enable-docker
```

The acting Environment Identity needs `service.privileged` on the Repository.
`repository_default` excludes it; an administrator grants it explicitly through
Policies and Grants. The server must also set
`HBR_MANAGED_DOCKER_PRIVILEGED=true`. See the
[privileged Service requirements](../reference/environments.md#managed-docker-service).
After merge and Configuration reconciliation, start a fresh Run and verify:

```bash
docker version
test -n "$DOCKER_HOST"
test -n "$HBR_MANAGED_DOCKER_SHARED_ROOT"
test -n "$HBR_MANAGED_DOCKER_HOST"
test ! -e /var/run/docker.sock
test -z "${HBR_HOST_DOCKER_ROOT:-}"
test ! -e /tmp/hbr-d
```

The workspace receives only its private daemon socket plus a same-path shared
root for nested bind sources and the daemon's Environment-network hostname. It
must not receive the host Docker socket, `HBR_HOST_DOCKER_ROOT`, or `/tmp/hbr-d`.

## Filesystems and bind mounts

The workspace, each Harbor Service, and containers launched by the managed
Docker daemon have separate filesystems. Service dependencies give network
ordering/readiness, not shared files. A Service volume belongs to that Service;
declaring the same volume name in another Service does not share it.

Docker resolves bind source paths **at the daemon**, not at the CLI. The
checkout (for example `/workspaces/hbr`) is not automatically shared with the
Docker Service. A bind of `$PWD` can fail with "bind source path does not
exist"; `-v` can instead create an empty directory on the daemon. Prefer
`--mount type=bind` so a missing source fails explicitly.

`HBR_MANAGED_DOCKER_SHARED_ROOT` names a same-path subtree visible to the
workspace and its private Docker Service. It is ephemeral scratch: Harbor may
recreate Service backing, and it is not durable project storage. Use a unique
child directory for bind-mounted inputs and outputs; check that the directory
exists and is writable. If the variable is absent, this Environment has no
managed shared subtree. A workspace-local path cannot replace it because the
daemon has a separate filesystem.

Images and named volumes are daemon-local. An image built on the outer host
does not exist in this daemon. `docker build` sends its build context to the
daemon, so building from checkout sources works; a runtime bind of that same
checkout is a different operation. Build and tag local container images through
this daemon before asking a development server to use them. Named volumes of
nested Docker containers are not Harbor Service volumes and disappear with the
owning Environment's daemon storage. Do not run global Docker prune commands or
remove images or volumes that another Run may use.

## Isolated bind fixture

This example pulls a
small test image into the private daemon; it leaves that shared image cache
alone. The subshell owns exactly one directory and its recorded container ID.

```bash
(
  set -eu
  test -n "$DOCKER_HOST"
  test -n "$HBR_MANAGED_DOCKER_SHARED_ROOT"
  test -n "$HBR_MANAGED_DOCKER_HOST"
  case "$HBR_MANAGED_DOCKER_SHARED_ROOT" in /*) ;; *) exit 1 ;; esac
  test -d "$HBR_MANAGED_DOCKER_SHARED_ROOT"
  test -w "$HBR_MANAGED_DOCKER_SHARED_ROOT"
  test ! -e /var/run/docker.sock
  test -z "${HBR_HOST_DOCKER_ROOT:-}"
  test ! -e /tmp/hbr-d
  docker version
  fixture_root="$(mktemp -d "$HBR_MANAGED_DOCKER_SHARED_ROOT/hbr-fixture.XXXXXX")"
  cleanup() {
    if test -s "$fixture_root/container.id"; then
      docker rm -f "$(cat "$fixture_root/container.id")" >/dev/null 2>&1 || return
    fi
    rm -rf -- "$fixture_root"
  }
  trap cleanup EXIT
  mkdir "$fixture_root/input"
  printf 'managed bind fixture\n' > "$fixture_root/input/probe"
  docker run --cidfile "$fixture_root/container.id" \
    --mount "type=bind,src=$fixture_root/input,dst=/fixture,readonly" \
    alpine:3.22 sh -eu -c 'test "$(cat /fixture/probe)" = "managed bind fixture"'
)
```

If cleanup cannot reach the daemon, retain the fixture directory and recorded
container ID for later scoped cleanup. Do not delete bind sources while a
container or development server still uses them.

Unix sockets have platform pathname limits. Use short Unix socket paths for
workspace-only tests. A socket bind-mounted into a nested container still needs
a daemon-visible source under the shared root; moving it to workspace-only
`/tmp` does not make it visible to Docker.

## Processes and published ports

For a long-running workspace process, use
`hbr env exec --background --name preview --keep-running -- <command>`.
Harbor init owns the process; `--keep-running` lets it outlive the Run, not the
Environment. Inspect it with `hbr env ps`. Expose workspace services with
`hbr env expose "$HBR_ENV_INSTANCE_ID" --https <port>`; repeated exposure
reuses the same Endpoint.

A nested container's published port belongs to the Docker Service. From the
workspace, connect to `http://$HBR_MANAGED_DOCKER_HOST:<published-port>`, not
workspace localhost. Check mappings with `docker port <container>` and ensure
the application listens on a container-reachable address. The hostname works
only on the Environment network, not on the outer host.
