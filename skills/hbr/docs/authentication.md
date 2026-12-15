# Sign in and manage access

Sign in to Harbor to use the web interface, CLI and Git as your own User.
A User is a person with an account on a Harbor server. Each request checks
your current permissions and any restrictions on the credential you use.

To start a server and invite its first User, follow
[installation setup](operate/local-installation.md#first-sign-in). To invite
others or manage shared automation, use
[server administration](operate/server-administration.md#browser-invitations-and-service-accounts).

## First browser sign-in

Open the private invitation link supplied by your administrator. Choose your
handle and display name, then create a passkey. An invitation is single use;
its deadline expires the unused link, not your account after acceptance.
Return to the same Harbor site to sign in with that passkey.

Passkeys are credentials, not necessarily individual devices. Your provider may
sync one to another computer or phone. Use a synced passkey or your
authenticator's cross-device support to sign in on another device. Once signed
in, add a passkey for a different provider or hardware key. You keep the same
Identity; a new device needs no invitation. Harbor does not promise synchronization
across providers.

If you lose access, ask the Operator for
[account recovery](reference/authentication.md#account-and-invitation-lifecycle).
Recovery requires replacement passkey enrollment and preserves your Identity and
permissions. It replaces existing passkeys and revokes sessions and issued
credentials. Knowledge of a handle or email address does not authorize recovery.

## Sign in from the CLI

Use the installed CLI:

```sh
hbr auth login https://harbor.example.net
hbr auth status
hbr repo ls
```

Login opens a browser and prints an approval URL and comparison code. For a
remote terminal, add `--no-browser` and open the URL on your laptop. Sign in
with your passkey if needed. Compare the browser's code with your terminal,
and approve only a login you started. Approval expires after five minutes
and works once.

The terminal receives its own named credential, valid for 30 days. It never
receives the passkey or browser cookie. CLI sessions follow your current
account permissions, including changes after login. `auth status` identifies
the selected installation and authenticated Identity.

A saved server target wins over local discovery even when its credential is
missing, expired or denied. Runtime cannot select Operator access. See
[connection selection](operate/local-installation.md#invocation-selection) for
alternate installations, private sockets and logout behavior.

To revoke this CLI credential and remove its local file:

```sh
hbr auth logout
```

You can also revoke it through Account security. Browser logout leaves CLI
access intact. Credentials are stored in private mode-0600 files under
`~/.hbr/credentials`.

## CLI access without a passkey

An authorized administrator can create a human account and privately supply
a one-time login grant. See
[account creation and issuance requirements](reference/authentication.md#human-accounts-and-one-time-cli-grants).
The grant expires after 15 minutes and appears only at issuance. Redeem it
through hidden terminal input:

```sh
hbr auth login https://harbor.example.net --one-time-token --setup-git
hbr auth status
hbr repo ls
```

For automation, use `--one-time-token-stdin` and supply the grant through stdin,
never a command argument. Login requires HTTPS, with the exact HTTP localhost
exception described in [installation settings](operate/local-installation.md#persistent-state).
`--token-stdin` instead stores an existing bearer credential; it does not
exchange a login grant.

The grant works once and supplies no permissions. Redemption saves a normal
30-day CLI session under current account permissions. It does not change Group
membership, enroll a passkey or create a browser session. CLI-only accounts
cannot sign into the browser until a supported passkey enrollment workflow
is completed. A replacement grant invalidates the previous unused grant,
leaving existing sessions and passkeys intact. Revoke a lost CLI credential
separately; compromise recovery is a separate destructive operation.

## Personal security

Open your name/avatar menu and choose **Account security**. It identifies you,
lists passkeys and browser sessions, and manages tokens acting as you. Your
access summary describes supported whole-repository capabilities. Narrower
Post or branch rules can still apply to each request.

- **Log out** ends this browser session. Passkeys and access tokens remain.
- **Sign out all browsers** ends every browser session. Remaining passkeys
  still work; access tokens remain.
- **Remove passkey** requires fresh authentication and signs out all browsers.
  At least one passkey must remain. Add another before removing your only one.
- **Revoke access** ends the named credential without deleting your Identity
  or passkeys. Revoking a CLI credential signs out that CLI.

### Personal access tokens

Personal access tokens act as you. Use them for scripts that should author work
as you. For shared automation, use a
[Service account](operate/server-administration.md#browser-invitations-and-service-accounts).
People and services use the same token controls.

When editing is locked, choose **Unlock with passkey**. Sensitive controls stay
disabled until verification succeeds and lock again after five minutes. Your
input is preserved.

**Full account access** follows the account's current permissions, including
permissions added later. **Restricted access** also requires each operation to
match the token's saved selections. Both remain subject to current Grants.
Creating a token never creates a Grant or adds Group membership.
Personal tokens use the same choices under **Personal security**.

A restricted token has additive Repository selections. Each selection chooses
all Repositories, including future Repositories, or a fixed list, and individual
operations. Permission checkboxes are grouped by the Harbor resources they affect.
Only permissions the account currently holds across the chosen Repositories can
be selected. The server repeats this check when creating the token.
No read access is included automatically. Installation permissions are selected separately.

For example, allow reading Git, Posts and artifacts on all Repositories.
Add a second Repository access box for creating, commenting on and assigning Posts
on `hbr`. That token reads existing and future Repositories, and writes only to
`hbr`, provided its account has those permissions. Selecting every listed
Repository still creates a fixed list. Only the explicit future-Repositories
choice covers Repositories created later.

The CLI accepts the same selections in a JSON file:

```json
{
  "selections": [
    {
      "repositories": ["@all-repositories"],
      "operations": ["git.read", "post.read", "artifact.read"]
    },
    {
      "repositories": ["hbr"],
      "operations": ["post.create", "post.comment", "post.assign"]
    }
  ],
  "installation": []
}
```

Save it as `dualla-access.json`, then issue and inspect the token:

```sh
hbr users tokens add dualla --name 'Dualla restricted' --access-file dualla-access.json --hours 24
hbr users tokens ls dualla --json
hbr users tokens revoke <full-token-UUID>
```

Tokens expire after one hour to 90 days. They are shown once; save them privately.
The token list includes expired tokens. Choose **Extend expiry** to keep the same
token value and access limits, or revoke it to remove it from the list.
The new expiry must be later than the current expiry, and within 90 days from now.
An expired token cannot extend itself. Sign in with another credential or ask an
authorized credential manager. Revoked tokens cannot be extended.
Extension does not extend underlying Grants or restore removed account permissions.
The CLI supports `hbr users tokens extend <full-token-UUID> --hours 720`.
Use `hbr auth login <url> --token-stdin` to supply a token to the CLI.
Revoking a token checks current credential-management permission and records an
audit Event. Issuing a token gives its creator no permanent revocation right.
Revoking a token leaves the account intact. Disabling the account stops all its
credentials. Creating a replacement token leaves older tokens active until you
revoke them. Existing credentials retain their saved restrictions and Grant
dependencies; Group enrollment never turns them into full tokens.

Managing another account's credentials requires installation `users.login.issue`.
It lets the caller sign in as that account and is separate from `users.manage`
and permission to manage Group memberships. A restricted credential, Run or Environment cannot export account credentials,
even when its selected operations include credential issuance. Use a browser
session, a live CLI login or a full account token. A signed-in account can create
its own tokens.
Browser issuance requires authentication within the last five minutes.

Service accounts can use `hbr grants request` to ask for missing permissions
and inspect their own requests. Approval changes the account's permissions.
A full token can then use the permission. A restricted token can use it only if
its saved selections already permit it. To add newly approved operations, ask a
credential manager for a replacement token. Approval never broadens an existing restricted token.

## Use your CLI sign-in for Git

Interactive login offers Git setup, with Yes as the default. Accept it to use
your CLI credential for Git on this HTTPS instance. For an existing login:

```sh
hbr auth setup-git
hbr auth status
hbr repo clone demo
cd demo
git fetch origin
```

The helper is part of the installed CLI; no separate package or token copy
is needed. Setup changes user-wide Git configuration only for the selected
HTTPS instance and preserves other instances' helpers. Rerun setup if you move
the CLI binary. Setup is unavailable in Runtime, whose Git transport is injected.

Noninteractive login changes Git configuration only with explicit `--setup-git`.
Use `--setup-git=false` to skip the interactive offer. Without persistent setup,
`hbr repo clone` can still use a verified saved CLI credential for its child
Git process; subsequent plain Git commands need setup.

Read access permits clone and fetch; push requires current Git-write permission.
A denial is not repaired by helper setup. Missing, expired or revoked credentials
require sign-in; connection failures require checking connectivity and
`hbr auth status`. The helper never retries with broader access.

To remove setup for the selected instance without revoking CLI sign-in:

```sh
hbr auth setup-git --remove
```

Manual Git authentication also works: use any nonempty username and paste an
access token at the password prompt. Never put tokens in URLs, arguments or
HTTP traces. See [Git credentials](reference/git-credentials.md) for helper
matching, overrides, revocation and removal details.

## Use your CLI sign-in for Environment SSH

Interactive login offers SSH setup. Choose an existing public-key file, an
identity available in your local SSH agent, or generation of a dedicated key.
Setup shows the selected fingerprint and configuration changes before asking
you to apply them. An empty choice skips setup.

For an existing login, run:

```sh
hbr auth setup-ssh
hbr auth status
```

Setup registers only the selected public key on your Harbor account and adds
an installation-specific `Include` to `~/.ssh/config`. Existing private keys
stay where they are; Harbor reads only their `.pub` files. For an agent
identity, Harbor saves a public-key selector and OpenSSH asks your local agent
to sign. Keep that identity available in your agent when connecting.

Dedicated generation runs `ssh-keygen` and prompts for a passphrase. OpenSSH
or your local agent unlocks the key when connecting. The private key stays
under `~/.hbr/ssh/`; it is never uploaded. These identities authenticate entry
into Environments and do not configure the outbound SSH agent inside them.

You can select an identity explicitly, including without a terminal:

```sh
hbr auth setup-ssh --identity ~/.ssh/id_ed25519
hbr auth setup-ssh --agent-key SHA256:your-key-fingerprint
```

Find available agent fingerprints with `ssh-add -l`. `--identity` reads the
matching `.pub` file and leaves private-key loading to OpenSSH. Interactive
setup also discovers public keys under `~/.ssh/`.

To generate a dedicated key, run `hbr auth setup-ssh --generate` in a terminal.
For unattended generation, explicitly choose an unencrypted key with
`hbr auth setup-ssh --generate --no-passphrase`. Generation never overwrites an
existing dedicated key; select that key with `--identity` instead.

`hbr auth login --setup-ssh` uses the same identity selection. It accepts
`--identity`, `--agent-key`, `--generate` and `--no-passphrase` too. Noninteractive
setup requires an explicit selection. Use `--setup-ssh=false` to skip the login
offer. Setup is unavailable in Runtime. Rerun setup if you move the `hbr` binary.

To remove Harbor-managed SSH configuration for the selected installation:

```sh
hbr auth setup-ssh --remove
```

Removal preserves your keys, their account registrations and your CLI sign-in.

See [SSH and editor access](reference/environments.md#ssh-and-editor-access)
for Environment SSH behavior, permissions and manual host configuration.
