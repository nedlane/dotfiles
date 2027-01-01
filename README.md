# dotfiles

Multi-host shell, tmux, Neovim, Git, and terminal configuration. Shared config
lives in `shared/`; each machine adds a small overlay from `hosts/<name>/`.
Host-specific prompt and tmux colors make the active machine obvious.

| Host | Type | tmux prefix | Accent | Profile |
|---|---|---|---|---|
| `mac` | macOS laptop | `C-Space` | blue | full |
| `wsl-desktop` | WSL2 desktop | `C-a` | mauve | full |
| `minipc` | homelab Linux | `C-b` | green | minimal |
| `minipc2` | homelab Linux | `C-b` | teal | minimal |
| `pi` | Raspberry Pi | `C-b` | red | minimal |
| `av` | Jetson race car | `C-b` | peach | minimal |
| `dev1` | cloud VPS | `C-b` | purple | minimal |

The full profile links the shared Git defaults. Identity and signing settings remain private in
`~/.config/dotfiles/gitconfig.local`. The minimal profile skips the shared Git
config so homelab machines without a signing key can still commit normally.
Override automatic selection with `DOTFILES_PROFILE=full` or
`DOTFILES_PROFILE=minimal`.

## Install

Clone the repository to the default location:

```sh
git clone https://github.com/nedlane/dotfiles ~/dotfiles
cd ~/dotfiles
```

Bootstrap the current machine:

```sh
./scripts/setup.sh
```

The setup script uses the same host detection as the linker:

- macOS selects `mac` and installs packages with Homebrew.
- WSL2 selects `wsl-desktop` and installs packages with apt.
- Other Linux machines use their short hostname and the no-sudo homelab setup.

Explicitly select a host when detection is not sufficient:

```sh
./scripts/setup.sh minipc
```

Homelab setup is per-user and requires `bash`, `tmux`, `git`, `curl`, and
`zsh` for the tmux session switcher. A C compiler (`cc`/`gcc`/`clang`) is recommended — the
nvim-treesitter rewrite compiles parsers with it; setup warns loudly if none is
found. It installs Neovim, tree-sitter, ripgrep, fd, fzf, and TPM
under the user's home directory, then enables a persistent `main` tmux session
with a systemd user service.

To only refresh symlinks without installing anything:

```sh
./scripts/link.sh             # auto-detect the host
./scripts/link.sh minipc      # or explicitly select a host
```

The linker records the selected host in `~/.config/dotfiles/host`. Managed targets are replaced directly without local backups.

On personal hosts the linker adds shared Bash startup to the existing
`~/.bashrc` and login profile. Bash uses the selected host overlay, and NVM
puts its configured default Node version on PATH. Linux uses `/bin/bash`;
macOS uses `/opt/homebrew/bin/bash` from the setup script.

After linking, use `chsh -s /bin/bash` on Linux or
`chsh -s /opt/homebrew/bin/bash` on macOS to change your account's login
shell. On macOS, add the Homebrew Bash path to `/etc/shells` first. Reload
an existing tmux server with `tmux source-file ~/.config/tmux/tmux.conf` so
new panes use Bash.

For a full-profile machine, create the private Git identity include after the
first link:

```sh
mkdir -p ~/.config/dotfiles
cp shared/git/gitconfig.local.example ~/.config/dotfiles/gitconfig.local
${EDITOR:-vi} ~/.config/dotfiles/gitconfig.local
```

This file is outside the repository and should contain your name, email, and
signing-key path.

Optionally enable a local pre-commit secret scan (catches a pasted token before
it ever leaves your machine; requires [gitleaks](https://github.com/gitleaks/gitleaks)):

```sh
git config core.hooksPath scripts/hooks
```

## tmux Session Switcher

Inside tmux, `<prefix> w` opens an fzf menu containing local sessions and
sessions from reachable Tailscale peers. Local sessions and connected proxies
appear first. The local Tailscale peer list makes `main` immediately available
for each online personal machine. Other recently seen sessions appear while
lists older than 20 seconds refresh in parallel.

- Selecting a local session switches to it directly.
- The personal machines' `main` entry attaches to the default session or
  starts it if needed.
- Selecting a remote session opens a local proxy over Tailscale SSH or
  switches directly to an existing proxy. Discovery and attachment can
  reuse the same SSH connection, which closes after 90 seconds of SSH idle.
  A new connection displays its destination while SSH connects.
- The proxy's outer status bar is hidden, leaving the remote machine's colored
  status bar visible.
- When the switcher leaves a proxy, it keeps the connection open for five
  minutes so you can switch back. Tmux closes it once the timer expires if
  the proxy has stayed detached.
- `<prefix> W` opens tmux's local-only session tree as a network-free fallback.

Remote peers need Tailscale SSH, tmux, and a tailnet ACL that permits access.
Live discovery skips Windows and offline peers.

## Coding agents

T3 Code is the project workspace. Personal instructions, skills and device
records are maintained in the private `~/projects/orchestrator` checkout.

The shared `claude-launch` command backs the `cl` shorthand on all hosts and
starts Claude Code with `--dangerously-skip-permissions`.

## Layout

```text
shared/
  bin/tmux-switch            local + Tailscale tmux session switcher
  git/gitconfig              shared Git config for full-profile hosts
  git/gitconfig.local.example
                              template for private identity and signing config
  nvim/                      lazy.nvim configuration
  systemd/user/              persistent homelab tmux service
  tmux/tmux.conf             shared tmux config and plugins
  bash/                      shared Bash startup and environment
  aliases.sh                 shell aliases and functions
  zsh/                       legacy Zsh startup
hosts/
  mac/                       macOS shell, tmux, Alacritty, and helper commands
  wsl-desktop/               WSL2 shell and tmux overlay
  minipc/                    homelab overlays
  minipc2/
  pi/
scripts/
  lib/host.sh                shared host detection
  link.sh                    safe host detection and symlink management
  setup.sh                   detected macOS, WSL2, or homelab bootstrap
```

## Adding a Host

1. Create `hosts/<name>/host.bash` and `hosts/<name>/host.tmux`.
2. Add any hostname mapping needed by `scripts/lib/host.sh`.
3. Run `./scripts/link.sh <name>`.

Unknown Linux machines default to their short hostname and use the minimal
profile.

## Publishing Safely

Run a full-history secret scan before publishing or pushing rewritten history:

```sh
gitleaks git --redact --log-opts='--all' .
```

The CI workflow repeats this scan on pushes and pull requests. Never place
credentials, private keys, tokens, or application-managed state in the
repository.

CI also validates Bash and Zsh syntax, ShellCheck, Lua syntax, the Neovim
lockfile and core configuration, tmux configuration loading, linker behavior on
Linux and macOS, switcher pruning behavior, executable modes, and workflow
syntax.

## License

[MIT](LICENSE)

## Personal skills and instructions

The private ~/projects/orchestrator checkout owns personal skills and global
instructions for both coding tools, including host overlays. scripts/link.sh
invokes its Python installer with the selected host. Without that checkout,
the public linker leaves personal instructions and skills untouched. Override
the checkout location with ORCHESTRATOR_DIR.
