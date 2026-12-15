# Use server-held SSH keys in an Environment

An Environment can expose an SSH agent backed by Harbor Secrets. `ssh`, `scp`
and Git use its `SSH_AUTH_SOCK` socket. The private keys stay in the Harbor
server; the Environment receives public identities and signatures.

Create a Repository Secret from an unencrypted private key:

```sh
hbr secrets add deployment-key --repo project --kind ssh-private-key --value-stdin < deployment-key
```

The `ssh-private-key` kind validates the key before saving it. Malformed,
encrypted, oversized or unsupported keys return an error. For example, an invalid
value reports `ssh-private-key: SSH private key is invalid or encrypted`.
A rejected rotation preserves the previous working key and revision.

Select the key in a named or inline Environment configuration:

```hcl
ssh_agent {
  keys = ["repo:deployment-key"]
}
```

Every reference names its owner: `repo:name` selects the consuming Repository,
and `host:name` selects the host. There is no fallback between owners. The
block requires 1 to 16 distinct references. Omitting it creates no agent socket.
Use `hbr env config add deployment --image deployment --ssh-key repo:deployment-key`
for a CLI-managed Environment configuration. Replacing an Environment
configuration without `--ssh-key` clears its selection; changing idle timeout
preserves it.

Grant the Automation's execution Identity `secret.use` for the selected Secrets;
Configuration selects keys and does not grant permission to use them.

One-off `hbr auto run --config` submissions with an SSH agent require
`--execution-binding` to select a stored Automation. Submissions without that
binding fail explicitly because they have no retained signing Identity. You can
also run the stored Automation directly with `hbr auto run <name>`.

## Keys and host verification

Supported keys are unencrypted OpenSSH private keys, RSA PKCS#1, EC private keys
and PKCS#8 PEM. Supported algorithms are Ed25519, RSA with 2048 to 8192 bits, and
ECDSA with the P-256, P-384 or P-521 curve. Private-key values are limited to
32 KiB. Encrypted keys, hardware keys, DSA and certificate wrappers are unsupported.
RSA SHA-256 and SHA-512 signing flags are supported.

Packets are limited to 256 KiB and signing data to 128 KiB. Requests have a
five-second deadline. Each connection permits eight concurrent server operations;
init accepts sixteen concurrent socket clients.

Configure `known_hosts` as you would for any SSH client. The agent does not
verify destination hosts or enforce a destination restriction. It rejects key
addition/removal, locking, forwarding extensions and unrelated agent operations.
No external agent is forwarded into the Environment.

## Access and lifetime

All processes within one Environment share its selected keys, including
compatible later Runs and surviving background processes. Run completion does
not revoke access. An incompatible Identity cannot reuse that Environment's
frozen permissions. Workload root and anyone controlling its container or daemon
can use the workload socket; it is not a boundary between those processes.

Each list or sign request checks current `secret.use` permission within the
Environment's original bounds. Manual Environments retain their launching
User's saved credential limits and expiry. Automation Environments retain their
checked execution binding and delegation limits. Revoking those permissions
denies new requests without a restart. Audit records identify the Environment
and Secret revision without recording private keys or signing data.

Rotation affects the next request. An old public identity stops signing after
its key is replaced. Deleted, denied or invalid keys are omitted from the
identity list; unrelated authorized keys remain usable. A list with no usable
keys fails. Creation fails for missing, invalid or unauthorized selections.

Existing Secrets with another kind can also be selected; the agent validates
their values during Environment creation and on every request. Invalid creation
reports the selected reference, for example
`SSH agent key "repo:deployment-key": SSH private key is invalid or encrypted`.
If such a Secret becomes invalid while the Environment runs, its identity is
omitted and signing fails. `ssh-add -L` fails when no selected keys remain usable;
SSH and Git then report their ordinary authentication errors. Save a valid
replacement to restore access without recreating the Environment.

A disconnect fails pending requests without replay. Fresh requests use the
reconnected control connection. A server or init restart requires a fresh binding
to persisted permissions. Stopping or destroying the Environment denies signing.
Signing becomes available once the Environment is running; manual bootstrap
setup runs before that state and cannot use the agent. Environment startup
fails if the container's init binary does not support the SSH agent.
