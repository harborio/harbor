# Git credentials

Use your saved CLI sign-in for HTTPS Git access. For the first commands, see
[signing in](../authentication.md#use-your-cli-sign-in-for-git).


## Configuration and clone behavior

Status reports whether Git is configured, or gives a setup command. Setup is safe
to repeat. It applies to the currently configured instance; sign in to another
instance to configure that one too. It preserves existing helper entries and
adds a Harbor-managed include under `~/.hbr/git/`, containing an instance-scoped
helper reset followed by Harbor's helper. This makes Harbor the helper for that
instance without letting earlier helpers supply or cache its password. Other
instances retain their existing helpers. Repository-local or more specific URL
settings can override this setup; inspect those when troubleshooting.

For scripts, opt in explicitly. Noninteractive login never prompts or changes
Git configuration unless requested:

```sh
hbr auth login https://harbor.example.net --no-browser --setup-git
# Or with a token supplied privately on stdin:
hbr auth login https://harbor.example.net --token-stdin --setup-git
```

Use `--setup-git=false` to skip the interactive offer. Even when persistent setup
is declined, `hbr repo clone` and the clone stage of `hbr repo add` supply the
helper to their child Git process for personal HTTPS instances when the saved
CLI credential verifies successfully. If it is missing, expired, revoked or
cannot be verified, they preserve Git's existing helper chain. Explicit
`auth setup-git` remains a persistent choice to use Harbor's helper for the
instance. After cloning through CLI sign-in, they print
`hbr auth setup-git` guidance for subsequent plain Git commands. Creating from
an existing checkout adds a remote; configure Git before fetching or pushing.
Runtime Git routing keeps its injected transport. Setup is unavailable in Runtime.

## Credential matching and verification

The helper returns a fixed nonempty username and the existing private CLI token
only for the matching HTTPS origin or exact HTTP localhost origin. Host case and explicit port 443 are equivalent;
non-default ports must match. Other HTTP origins and foreign hosts receive nothing. Harbor
instance URLs must be origins without path prefixes. Git normally omits the URL
path; if `credential.useHttpPath=true`, the helper accepts repository paths ending
in `.git`, including namespaced paths such as `team/demo.git`, and rejects
traversal, escaped paths and API paths. Server permissions still decides which
repositories and writes the credential permits.

Each `get` reads the current private file and verifies the credential with the
instance before returning it. Renewing CLI login therefore needs no Git config
change. Missing, expired, revoked or logged-out credentials return no password
and print sign-in guidance on stderr. Connection failures return no password;
check connectivity and `hbr auth status`. The helper does not log in, issue tokens,
refresh permissions or retry with broader access. Read access permits clone/fetch;
push requires current Git-write permission. A permission denial is not repaired
by helper setup.

Git `store` and `erase` are deliberate no-ops: Git cannot overwrite or delete your
CLI credential, and a rejected push must not sign out the CLI. Use `hbr auth logout`
to revoke and remove it. Browser logout is independent. Tokens appear only on the
private helper protocol pipe, never in Git config, URLs or command arguments.
Avoid Git HTTP traces or credential-protocol debugging output containing secrets.

## Removing setup

`hbr auth setup-git --remove` unlinks only that instance's managed include and restores the prior helper
chain. It leaves the inert include file on disk. Manually configured helper
entries are independent: remove their exact values with `git config
--global --fixed-value --unset-all <key> <value>` using their original scope.

Removal does not revoke CLI sign-in. Manual Git authentication remains supported:
use any nonempty username and paste an access token at the password prompt.
Never place the token in the URL or command arguments.

