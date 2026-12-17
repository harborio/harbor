# Harbor

Harbor gives your agents somewhere real to work: code, CI, and automations on one self-hosted platform. It's the fastest way to production.

Start with the [overview](skills/hbr/docs/overview.md).

## Install the Harbor CLI

On Linux or macOS, choose Bash, mise or a manual download. Use the same
method to upgrade. Linux downloads also include the server.

### Install or upgrade with Bash

Install Git, curl, jq and either sha256sum or shasum.
Run this command to install the most recently published Harbor CLI,
including prereleases. Run it again to upgrade.

```sh
curl -fsSL https://raw.githubusercontent.com/harborio/harbor/main/install.sh | bash
```

To inspect the [script](install.sh) first or choose a specific release,
download it and pass a published tag. This example installs prerelease
`v0.0.3`.

```sh
curl -fsSLo install.sh https://raw.githubusercontent.com/harborio/harbor/main/install.sh
bash install.sh v0.0.3
```

The script checks the download's SHA-256 against the release manifest and
runs the client to check its version. It installs only `~/.local/bin/hbr`
and a hidden file there that identifies its copy. It leaves shell settings
alone. If needed, add the directory to your path for this shell.

```sh
export PATH="$HOME/.local/bin:$PATH"
hbr version
```

### Install with mise

Install Git separately. The [mise GitHub backend](https://mise.jdx.dev/dev-tools/backends/github.html)
selects the latest eligible release, including prereleases, and names the
binary `hbr`. To set your user-wide default, run these commands outside a
project. For one project, run them in its directory and omit `-g`.

```sh
git --version
mise use -g 'github:harborio/harbor[bin=hbr,prerelease=true]@latest'
mise which hbr
mise exec -- hbr version
```

Check that the path points to the mise installation and the version matches
a [published release](https://github.com/harborio/harbor/releases).
If your shell doesn't activate mise, prefix the `hbr` commands below with
`mise exec --`.

This README can change before a release is public. mise also skips releases
younger than its minimum release age. If none qualify, retry at the time
mise reports.

### Download manually

Download one file and `manifest.json` from
[Harbor v0.0.4](https://github.com/harborio/harbor/releases/tag/v0.0.4).
If that release is still private, choose a published release instead.
Use `amd64` for x86-64 and `arm64` for 64-bit ARM, including Apple silicon.

| Platform | amd64 file | arm64 file |
| --- | --- | --- |
| Linux binary | hbr-linux-amd64 | hbr-linux-arm64 |
| Debian or Ubuntu | hbr-linux-amd64.deb | hbr-linux-arm64.deb |
| Fedora | hbr-linux-amd64.rpm | hbr-linux-arm64.rpm |
| Arch Linux | hbr-linux-amd64.pkg.tar.zst | hbr-linux-arm64.pkg.tar.zst |
| macOS binary | hbr-darwin-amd64 | hbr-darwin-arm64 |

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

## Connect to an existing Harbor server

On Linux or macOS, replace the example address with your server's HTTPS
address and follow the
[sign-in guide](skills/hbr/docs/authentication.md#sign-in-from-the-cli).

```sh
hbr auth login https://harbor.example.net
hbr auth status
hbr auth setup-git
```

## Host your own server (optional)

On Linux, run `hbr serve` to start Harbor at `http://localhost:8080`.
Follow [first sign-in](skills/hbr/docs/operate/local-installation.md#first-sign-in)
in another terminal to invite the first User.

macOS cannot yet host a Harbor server.

## Read the documentation

Read the [documentation](skills/hbr/docs/README.md) offline with `hbr docs`.
For a local agent, see the [hbr skill](skills/hbr/SKILL.md) and
[installation instructions](skills/hbr/docs/local-agent-skills.md).
