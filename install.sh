#!/usr/bin/env bash
set -euo pipefail

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

download() {
    curl -qfsSL --proto '=https' --proto-redir '=https' "$1" -o "$2"
}

# GitHub's /latest skips prereleases. Compare publication times across pages
# because a draft created earlier can be published after a newer release.
release_tag() {
    local api=https://api.github.com/repos/harborio/harbor/releases page=1 count
    if (( $# )); then
        download "$api/tags/$1" "$work/release.1" || return 1
    else
        while :; do
            download "$api?per_page=100&page=$page" "$work/release.$page" || return 1
            count=$(jq -er 'select(type == "array") | length' "$work/release.$page") || return 1
            [[ $count == 100 ]] || break
            ((page += 1))
        done
    fi
    jq -ser --arg pattern "$tag_pattern" '
        flatten(1)
        | map(select(.draft == false and .published_at and (.tag_name | test($pattern))))
        | max_by(.published_at) | .tag_name
    ' "$work"/release.*
}

digest() {
    "${hash[@]}" < "$1" | awk '{print $1}'
}

check_version() {
    local output
    output=$(env -i HOME="$work" PATH="$PATH" "$1" version) ||
        fail "Could not run $asset."
    [[ ${output%%$'\n'*} == "CLI Version: ${tag#v}" ]] || fail "Expected hbr $tag."
}

other_install() {
    case "$1" in
        "$mise"/*|*/mise/*) fail "Found $1. Upgrade hbr with mise." ;;
        */Cellar/*|*/Caskroom/*|*/homebrew/*|*/.linuxbrew/*) fail "Found $1. Upgrade hbr with Homebrew." ;;
        *) fail "Found $1. Use the original installer to upgrade hbr or move that copy aside first." ;;
    esac
}

# A hard link records both the installed inode and its original checksum.
# Recheck both after downloading, before replacing the executable.
check_install() {
    current=
    if [[ -L $target ]]; then
        other_install "$target -> $(readlink "$target")"
    elif [[ -e $target ]]; then
        [[ -f $target && -x $target ]] || other_install "$target"
        current=$(digest "$target")
        local receipt="$bin/.hbr-standalone-$current"
        [[ ! -L $receipt && $receipt -ef $target ]] || other_install "$target"
    fi

    local path
    for path in "$mise"/installs/*/*/{,bin/}hbr "$mise"/shims/hbr \
        "${HOMEBREW_PREFIX:-/opt/homebrew}"/bin/hbr /usr/local/bin/hbr \
        /home/linuxbrew/.linuxbrew/bin/hbr; do
        if [[ -L $path ]]; then
            other_install "$path -> $(readlink "$path")"
        elif [[ -x $path ]]; then
            other_install "$path"
        fi
    done
    while IFS= read -r path; do
        # Renaming hbr updates only this directory entry, even for hard links.
        [[ ${path%/*} -ef $bin ]] || other_install "$path"
    done < <(type -aP hbr || true)
}

main() {
    [[ $# -le 1 ]] || fail 'Usage: bash install.sh [vX.Y.Z]'
    [[ ${HOME:-} == /* ]] || fail 'Set HOME to your home directory and try again.'
    local tag_pattern='^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
    if (( $# )); then
        [[ $1 =~ $tag_pattern ]] || fail 'Choose a release tag such as v0.0.3.'
    fi
    local os arch tool
    case $(uname -s) in
        Linux) os=linux ;;
        Darwin) os=darwin ;;
        *) fail 'Use Linux or macOS.' ;;
    esac
    case $(uname -m) in
        x86_64|amd64) arch=amd64 ;;
        arm64|aarch64) arch=arm64 ;;
        *) fail 'Use an amd64 or arm64 system.' ;;
    esac
    for tool in curl jq git; do
        command -v "$tool" >/dev/null || fail "Install $tool and try again."
    done
    git --version >/dev/null || fail 'Install Git and try again.'
    local hash=(sha256sum)
    if ! command -v sha256sum >/dev/null; then
        command -v shasum >/dev/null || fail 'Install sha256sum or shasum and try again.'
        hash=(shasum -a 256)
    fi

    local bin="$HOME/.local/bin" mise="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}"
    local target="$bin/hbr" current
    check_install
    mkdir -p "$bin"
    work=$(mktemp -d "$bin/.hbr-install.XXXXXXXX")
    trap 'rm -rf "$work"' EXIT
    trap 'exit 1' INT TERM HUP

    local tag url asset="hbr-$os-$arch" expected
    tag=$(release_tag "$@") || fail 'Could not select a published Harbor release. Check GitHub and try again.'
    [[ $tag =~ $tag_pattern && $tag == "${1-$tag}" ]] || fail 'Unexpected release tag.'
    url="https://github.com/harborio/harbor/releases/download/$tag"
    download "$url/manifest.json" "$work/manifest"
    expected=$(jq -er --arg version "${tag#v}" --arg asset "$asset" \
        'select(.version == $version) | .sha256[$asset]' "$work/manifest") ||
        fail "Missing manifest entry for $asset at $tag."
    [[ $expected =~ ^[a-f0-9]{64}$ ]] || fail "Invalid SHA-256 for $asset."

    if [[ $current == "$expected" ]]; then
        check_version "$target"
        echo "hbr $tag is already installed at $target."
    else
        download "$url/$asset" "$work/hbr" || fail "Could not download $asset. Try again."
        [[ $(digest "$work/hbr") == "$expected" ]] || fail "SHA-256 mismatch for $asset."
        chmod 755 "$work/hbr"
        check_version "$work/hbr"

        local previous=$current
        check_install
        [[ $previous == "$current" ]] || fail 'Installation changed. Try again.'
        local receipt="$bin/.hbr-standalone-$expected"
        # An interrupted install can leave a link without a matching target.
        # Its name alone does not establish ownership.
        if [[ -e $receipt || -L $receipt ]]; then
            printf 'Found an unmatched installation file. Move it aside and rerun the installer.\n' >&2
            printf 'mv -i %q %q\n' "$receipt" "$receipt.saved" >&2
            exit 1
        fi
        ln "$work/hbr" "$receipt"
        if ! mv -f "$work/hbr" "$target"; then
            rm "$receipt"
            fail "Could not install $target."
        fi
        if [[ -n $previous ]]; then
            rm "$bin/.hbr-standalone-$previous"
        fi
        echo "Installed hbr $tag at $target."
    fi
    if [[ :$PATH: != *":$bin:"* ]]; then
        echo 'To use hbr in this shell, run export PATH="$HOME/.local/bin:$PATH"'
    fi
}

main "$@"
