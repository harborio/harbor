# Editor support

`hbr editor` installs offline syntax highlighting for Harbor Configuration (`.hbr`) files.
It supports a raw TextMate grammar, a local VS Code extension, Vim, and Neovim.

The installation commands work inside Harbor Environments without public API
credentials. Installation is explicit and targets the user profile inside the
Environment; it does not install support on your host. VS Code installation
still requires the `code` CLI in that Environment, or you can export the VSIX.

## Install syntax highlighting

Check the targets, inspect their files, then install the target for your editor:

```sh
hbr editor ls
hbr editor print vscode
hbr editor install vscode
```

`print` writes the generated files to standard output for inspection. `export`
writes them to a directory without changing editor configuration:

```sh
hbr editor export textmate ./editor-assets
hbr editor export vscode ./editor-assets
```

VS Code export includes the exploded extension files and `hbr-blocks.vsix`.

Installation and removal are non-interactive and safe to repeat. Harbor only
removes files it recognizes as its own. If a destination contains unrelated
content, the command stops and names the path; inspect it before explicitly
using `--force`.

```sh
hbr editor uninstall vim
```

Vim uses `~/.vim`. Neovim uses `~/.config/nvim` on Linux and macOS (or
`$XDG_CONFIG_HOME/nvim`) and `%LOCALAPPDATA%\nvim` conventions on Windows.
VS Code installation requires the `code` CLI on `PATH`. Harbor packs a VSIX
and runs
`code --install-extension <vsix> --force`; the CLI is the only writer of the
extensions directory. To install elsewhere, export the VSIX and transfer it
to a machine with that CLI:

```sh
hbr editor export vscode ./editor-assets
code --install-extension ./editor-assets/hbr-blocks.vsix --force
```

Use `--home` to target a different user profile, such as a portable installation.
For VS Code, it passes `--extensions-dir` and `--user-data-dir` under that profile.

Restart the editor or reload its window after installation. In VS Code, use
**Developer: Reload Window** and confirm the status bar language is
`HBR Blocks` rather than Plain Text or HCL.

## Language server

`hbr editor lsp` runs the `.hbr` language server over standard input and
output. It needs no Harbor server, Repository, network connection, or user
configuration. Configure an editor LSP client to start this command for
`*.hbr` files. The client must find `hbr` on `PATH` and recognize the `hbr` filetype.

For Neovim, install syntax support with `hbr editor install neovim` and restart
the editor first. Put this in your Lua configuration if your Neovim provides
`vim.lsp.config` and `vim.lsp.enable`:

```lua
vim.lsp.config.hbr = {
  cmd = { "hbr", "editor", "lsp" },
  filetypes = { "hbr" },
  root_markers = { ".hbr", ".git" },
}
vim.lsp.enable("hbr")
```

In VS Code, use an extension or client configuration that launches
`hbr editor lsp` for the `hbr` language. Vim requires an LSP client plugin and
the same command. The offline syntax installers do not modify LSP settings or
install those dependencies.

The server provides incremental synchronization, syntax and Harbor-profile
diagnostics, whole-document formatting, document symbols, and conservative
hover and completion information.

Diagnostics use open buffers in the same `.hbr` directory tree. Standalone
files share declarations with open buffers in their parent directory. Open the
file containing `profile { version = "hbr-blocks/v2" }` to enable v2 placement
hints across that group. Without a selector, placement checks accept either
layout; completion offers declarations shared by both.

The server checks syntax, profile declarations, and resource fields, types and
values. It does not read `file()` contents. Imports produce diagnostics in both
profiles and do not join buffer groups.

Save your files, then run `hbr config check .hbr` from the Repository root for
cross-resource reference and file-content validation. See
[Configuration](configuration.md) for profile selection and validation.
