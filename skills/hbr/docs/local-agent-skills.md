# Use hbr from a local agent

A command-line agent in your development Environment can learn Harbor workflows
from the skill bundled in the installed `hbr` binary:

```sh
hbr skill ls
hbr skill install codex
# Or, for Claude Code:
hbr skill install claude
```

Run these commands in your own terminal inside the Environment, as the same user
who runs the agent. Installation needs no source checkout, network access, provider
login, or Harbor connection. It does not install the agent executable. Start a new
agent session after installation and ask it to use the hbr skill.

`ls` reports each supported target, whether its executable is on `PATH`, its
bundle state, and the resolved destination. PATH availability is only an executable
lookup, not a version, login, or skill-loading check. You can install before the
agent is on PATH. States are `not installed`, `installed` (matches this binary),
`update available` (an intact older bundle), or `conflict`.

Supported destinations:

- **Codex**: `~/.agents/skills/hbr`. When `CODEX_HOME` is explicitly set,
  use `$CODEX_HOME/skills/hbr`, the backward-compatible user skill location.
- **Claude Code**: `~/.claude/skills/hbr`, or
  `$CLAUDE_CONFIG_DIR/skills/hbr` when set.

Home follows the operating system user-home convention (`HOME` on Unix,
`USERPROFILE` on Windows). Config overrides must be absolute paths.
`hbr skill --home /workspace/developer-home install codex` selects another user
home and ignores both agent config overrides. Use the same home when starting
the agent. `XDG_CONFIG_HOME` does not relocate these skill destinations.

These conventions were checked against the
[Codex skill loader](https://github.com/openai/codex/blob/main/codex-rs/ext/skills/src/host_roots.rs),
[Claude Code skills documentation](https://code.claude.com/docs/en/skills), and
[Claude Code configuration documentation](https://code.claude.com/docs/en/settings).
Other agents are not yet supported; `hbr skill ls` is the supported-target catalog.

Repeat installation is safe. An unchanged bundle is left alone; an intact older
bundle is replaced with the complete embedded skill, including supporting files.
The bundle includes the complete user documentation under `docs/`, with paths
relative to the skill directory. Agents can follow it offline outside a source
checkout. Its guidance matches the binary that installed or materialized it.
After a server upgrade, new Runs receive its bundled skill; existing sessions
can retain earlier guidance.

The installer records file checksums in `.hbr-skill.json`. Missing, edited,
unowned, or additional files cause a conflict before replacement. Back up and
move the conflicting `hbr` directory, then reinstall; there is no force flag.
Do not edit the ownership manifest. Sibling skills are left alone.

Installation stages files beside the destination and serializes `hbr` installers
with an `hbr.hbr-install-lock` directory. If interrupted during replacement,
first confirm no installer is running. Inspect that directory for a `previous`
bundle and restore it or move it to a safe backup location. Remove only the empty
lock directory with `rmdir`, then retry. Never recursively delete a populated lock.
Do not edit the bundle during installation.

These local filesystem commands are available in client, server, and Runtime
placements, including manual and Run-backed Environments. Runtime help lists
them and they require no additional permissions. Runtime startup still validates
the injected channel and its frozen permissions as usual. Use the
injected `hbr` CLI inside an Environment; its bundled skill follows the server
version that supplies that CLI. Managed Runs continue to receive their configured
skills through existing Run injection. Installing a local skill does not grant
Harbor credentials or permissions; normal Harbor authentication still applies when
the agent later uses server operations.
