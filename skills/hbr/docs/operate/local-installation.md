# Local installation and connection selection

## Persistent state

`hbr serve` defaults to `localhost:8080` and authentication origin
`http://localhost:8080`. HTTP authentication is accepted only for the exact
`localhost` hostname; its listener must be loopback. Browser passkeys use
`localhost` as their relying-party ID. Loopback IP addresses and localhost
subdomains are not plaintext authentication origins. Remote serving requires an
explicit canonical HTTPS `--authentication-origin`, including when using a proxy.
`--public-origin`, when supplied, must match it.

Default installation paths are:

- Linux: `$XDG_DATA_HOME/hbr` when XDG_DATA_HOME is absolute, otherwise
  `$HOME/.local/share/hbr`.
- macOS: `$HOME/Library/Application Support/hbr`.
- Windows: `%LOCALAPPDATA%\hbr`.

The OS-authenticated server socket currently requires Linux. Other platform
paths reserve consistent state locations; they do not provide a substitute for
peer authentication on unsupported platforms.

The directory contains `hbr.db`, `secrets.key`, repository bundles and
`operator.sock`. No checkout or working-directory discovery changes it. Existing
explicit installation data is never moved, copied or adopted automatically.
Continue starting existing installations with their original options. If the
current directory contains an old `hbr.db`, startup requires an explicit
`--repo-path .` (or another explicit store) instead of silently switching state.

`--repo-path` selects another repository store, with its database, key and
socket defaulting beneath that directory. `--db-path`, `--secrets-key-path`,
`--operator-socket`, `--listen-addr` and `--authentication-origin` override those
values. Database/key overrides require explicit `--repo-path` so the repository
store is unambiguous. An explicit socket parent must already be private and owned
by the server OS user. An explicit repository store with a socket underneath it
must likewise be private. Harbor never relaxes existing directory permissions.
Port or socket collisions fail startup; Harbor does not choose another port or
installation. Stop the previous server or explicitly choose another port/socket.
Changing the browser origin can make existing passkeys unusable; retain it across
restarts.

## First sign-in

On Linux, start Harbor with `hbr serve`. In another terminal, with no saved
server login, create an invitation through the private Operator socket:

```sh
hbr auth status
hbr users invite --group administrators
```

Status identifies the installation, `local-user`, Operator mode, Server
placement and Unix channel. Operator is trusted OS access, not a human account.
Never mount its socket into Agent Environments. Open the private invitation URL,
choose a handle and display name, and create a passkey. Keep the hostname and
database stable. Then use [CLI sign-in](../authentication.md#sign-in-from-the-cli).

For a remote installation, choose persistent storage and a stable HTTPS origin.
Configure an HTTPS reverse proxy to the loopback listener:

```sh
install -d -m 700 "$HOME/harbor" "$HOME/harbor/repos" "$HOME/harbor/operator"
hbr serve --repo-path "$HOME/harbor/repos" --listen-addr 127.0.0.1:8097 \
  --authentication-origin https://harbor.example.net \
  --operator-socket "$HOME/harbor/operator/control.sock"
```

Create its first invitation with:

```sh
hbr --socket "$HOME/harbor/operator/control.sock" users invite --group administrators
```

Share invitation links privately. Only health responses and necessary sign-in
and static resources are public; unsupported operations remain denied.

## Invocation selection

1. Runtime markers select Runtime first. `--operator` and `--socket` are denied;
   an absent, invalid or denied Runtime channel cannot select another channel.
2. `--operator` selects the default local socket. `--socket /absolute/path`
   selects another installation and implies Operator. They may be combined.
   Saved credentials are preserved and ignored for that invocation.
3. Otherwise a saved URL in `~/.hbr/config.toml` selects that server as an ordinary
   user/client, even if its token is absent, invalid, expired or denied.
4. With no saved URL, the CLI contacts the default private socket. Only a
   successful OS-authenticated identity response establishes Operator/Server.
   An unavailable or rejected socket produces an error, never an HTTP fallback.

`repo create` in Operator mode creates the repository on the server by default;
sign in and use `hbr repo clone <name>` to connect a checkout. User mode retains
the usual automatic clone/remote setup. `--skip-clone` explicitly controls this
behavior.

Operator is an invocation mode, attributed to the installation's `local-user`.
It retains endpoint validation and data-integrity checks. User authentication
never becomes Operator because of an error or permission denial. Server-wide
resource scope does not itself imply Server placement.

`auth status` shows installation ID, identity, mode, placement and channel.
Server startup prints installation ID, state directory, Operator identity,
Server placement, socket and browser origin. A saved remote target remains remote
regardless of the current directory or local socket availability.

`auth login [url]` accepts an explicit URL or uses the selected server. For a
local socket it obtains the browser origin from that authenticated installation.
An explicit URL conflicts with `--socket`; `auth login` rejects `--operator`
because login always creates a user credential. To choose an alternate local
installation use `hbr --socket /private/path/operator.sock auth login`.
`serve` uses `--operator-socket` and rejects client selection flags.

`auth logout` revokes and removes the saved CLI credential. It rejects
`--operator` and `--socket`. For the default `http://localhost:8080` login it also
clears the saved URL, so the next invocation can discover local Operator access.
For other origins it retains the selected URL and requires a new login; it never
silently switches a remote installation to local administration. Browser sessions
and passkeys are unaffected. An unreachable server leaves the credential intact
until revocation can complete.
