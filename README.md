# Harbor

Harbor gives your agents somewhere real to work: code, CI, and automations on one self-hosted platform. It's the fastest way to production.

Start with the [overview](skills/hbr/docs/overview.md).

## Choose a download

Download one file and `manifest.json` from
[Harbor v0.0.3](https://github.com/harborio/harbor/releases/tag/v0.0.3).
Use `amd64` for x86-64 and `arm64` for 64-bit ARM, including Apple silicon.

| Platform | amd64 file | arm64 file |
| --- | --- | --- |
| Linux binary | hbr-linux-amd64 | hbr-linux-arm64 |
| Debian or Ubuntu | hbr-linux-amd64.deb | hbr-linux-arm64.deb |
| Fedora | hbr-linux-amd64.rpm | hbr-linux-arm64.rpm |
| Arch Linux | hbr-linux-amd64.pkg.tar.zst | hbr-linux-arm64.pkg.tar.zst |
| macOS client only | hbr-darwin-amd64 | hbr-darwin-arm64 |

## Verify and install

Run the checksum command for your system with the filename you downloaded.

```sh
# Linux
sha256sum hbr-linux-amd64.deb
# macOS
shasum -a 256 hbr-darwin-arm64
```

Compare the result with the value for that filename under `sha256` in
`manifest.json`. Stop if they differ.

On Linux, choose the command for your package and adjust the architecture.
The package manager installs Git as a dependency.

```sh
sudo apt install ./hbr-linux-amd64.deb
sudo dnf install ./hbr-linux-amd64.rpm
sudo pacman -U ./hbr-linux-amd64.pkg.tar.zst
```

For a standalone binary, install Git separately. Replace the filename below
with your verified download and put `hbr` on your path.

```sh
mkdir -p "$HOME/.local/bin"
install -m 755 hbr-linux-amd64 "$HOME/.local/bin/hbr"
export PATH="$HOME/.local/bin:$PATH"
git --version
hbr --help
```

## Start or connect

On Linux, run `hbr serve` to start Harbor at `http://localhost:8080`.
Follow [first sign-in](skills/hbr/docs/operate/local-installation.md#first-sign-in)
in another terminal to invite the first User.

On a Mac, use the CLI as a client of a Linux server. Replace the example
address with your server's HTTPS address and follow the
[sign-in guide](skills/hbr/docs/authentication.md#sign-in-from-the-cli).

```sh
hbr auth login https://harbor.example.net
hbr auth status
hbr auth setup-git
```

Read the [documentation](skills/hbr/docs/README.md) offline with `hbr docs`.
For a local agent, see the [hbr skill](skills/hbr/SKILL.md) and
[installation instructions](skills/hbr/docs/local-agent-skills.md).
