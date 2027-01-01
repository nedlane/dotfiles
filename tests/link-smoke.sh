#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
hosts=(mac wsl-desktop minipc minipc2 pi dev1)

fail() {
  echo "link smoke test failed: $*" >&2
  exit 1
}

assert_link() {
  local path=$1 target=$2
  [[ -L "$path" ]] || fail "$path is not a symlink"
  [[ "$(readlink "$path")" == "$target" ]] || fail "$path points to $(readlink "$path"), expected $target"
}

for host in "${hosts[@]}"; do
  home="$(mktemp -d)"
  trap 'rm -rf "${home:-}"' EXIT

  mkdir -p "$home/.config"
  printf '# existing Zsh config\n' > "$home/.zshrc"
  printf '[[ $- == *i* ]] || return 0\nalias local_alias="echo local"\n' > "$home/.bashrc"
  printf 'export LOCAL_LOGIN=1\n' > "$home/.profile"
  if [[ $host == mac ]]; then
    printf 'export MAC_LOGIN=1\n' > "$home/.bash_profile"
  fi
  printf 'shadowing tmux config\n' > "$home/.tmux.conf"

  HOME="$home" XDG_CONFIG_HOME="$home/.config" DOTFILES_DIR="$ROOT" \
    "$ROOT/scripts/link.sh" "$host" > "$home/first-link.log"

  grep -Fxq '# existing Zsh config' "$home/.zshrc" || fail "changed Zsh startup"
  grep -Fxq 'alias local_alias="echo local"' "$home/.bashrc" || fail "lost local Bash settings"
  HOME="$home" XDG_CONFIG_HOME="$home/.config" \
    bash --noprofile --norc -c 'source "$HOME/.bashrc"; [[ -n $CARGO_TARGET_DIR ]]' \
    || fail "$host Bash environment did not load for a remote command"
  HOME="$home" XDG_CONFIG_HOME="$home/.config" DOTFILES_NO_TMUX=1 \
    bash --noprofile --norc -ic 'source "$HOME/.bash_profile"; declare -F cl && alias local_alias' \
    > "$home/bash.log" 2>&1 || fail "$host Bash startup did not load"

  assert_link "$home/.config/tmux/tmux.conf" "$ROOT/shared/tmux/tmux.conf"
  assert_link "$home/.config/nvim" "$ROOT/shared/nvim"
  assert_link "$home/.config/git/ignore" "$ROOT/shared/git/ignore"
  assert_link "$home/.config/dotfiles/host.tmux" "$ROOT/hosts/$host/host.tmux"
  assert_link "$home/.local/bin/tmux-switch" "$ROOT/shared/bin/tmux-switch"
  assert_link "$home/.local/bin/claude-launch" "$ROOT/shared/bin/claude-launch"
  [[ "$(cat "$home/.config/dotfiles/host")" == "$host" ]] || fail "recorded host does not match $host"

  [[ ! -e "$home/.claude/CLAUDE.md" ]] || fail "public linker generated personal instructions"
  [[ ! -e "$home/.codex/AGENTS.md" ]] || fail "public linker generated personal instructions"

  [[ ! -e "$home/.tmux.conf" ]] || fail "shadowing tmux config remains"
  [[ -z "$(find "$home" -maxdepth 1 -name 'dotfiles-pre-link-backup-*' -print)" ]] || fail "unexpected backup"

  case "$host" in
    mac)
      grep -Fxq 'export MAC_LOGIN=1' "$home/.bash_profile" || fail "lost Mac Bash profile"
      assert_link "$home/.gitconfig" "$ROOT/shared/git/gitconfig"
      assert_link "$home/.config/alacritty" "$ROOT/hosts/mac/alacritty"
      assert_link "$home/.local/bin/desk" "$ROOT/hosts/mac/bin/desk"
      assert_link "$home/.local/bin/desk-attach" "$ROOT/hosts/mac/bin/desk-attach"
      assert_link "$home/.local/bin/kitty-tmux-main" "$ROOT/hosts/mac/bin/kitty-tmux-main"
      ;;
    wsl-desktop)
      assert_link "$home/.gitconfig" "$ROOT/shared/git/gitconfig"
      [[ ! -e "$home/.config/alacritty" ]] || fail "$host unexpectedly linked Alacritty"
      ;;
    *)
      [[ ! -e "$home/.gitconfig" ]] || fail "$host unexpectedly linked the full-profile Git config"
      ;;
  esac

  HOME="$home" XDG_CONFIG_HOME="$home/.config" DOTFILES_DIR="$ROOT" \
    "$ROOT/scripts/link.sh" "$host" > "$home/second-link.log"
  grep -q 'All links already in place' "$home/second-link.log" || fail "$host relink was not idempotent"
  [[ $(grep -cF 'nedlane/dotfiles Bash startup' "$home/.bashrc") == 1 ]] || fail "duplicated Bash startup"

  rm -rf "$home"
  trap - EXIT
done

home="$(mktemp -d)"
trap 'rm -rf "$home"' EXIT
HOME="$home" XDG_CONFIG_HOME="$home/.config" DOTFILES_DIR="$ROOT" DOTFILES_PROFILE=full \
  "$ROOT/scripts/link.sh" minipc >/dev/null
assert_link "$home/.gitconfig" "$ROOT/shared/git/gitconfig"

rm -- "$home/.bash_profile"
printf 'export LOCAL_LOGIN=1\n' > "$home/.bash_login"
HOME="$home" XDG_CONFIG_HOME="$home/.config" DOTFILES_DIR="$ROOT" \
  "$ROOT/scripts/link.sh" mac >/dev/null
[[ ! -e "$home/.bash_profile" ]] || fail "shadowed existing .bash_login"
grep -Fxq 'export LOCAL_LOGIN=1' "$home/.bash_login" || fail "lost local login settings"
grep -Fxq '# nedlane/dotfiles Bash login' "$home/.bash_login" || fail "missed .bash_login"

av_home="$home/av"
mkdir -p "$av_home"
HOME="$av_home" XDG_CONFIG_HOME="$av_home/.config" DOTFILES_DIR="$ROOT" \
  "$ROOT/scripts/link.sh" av >/dev/null
assert_link "$av_home/.zshrc" "$ROOT/shared/zsh/zshrc"
[[ ! -e "$av_home/.bashrc" ]] || fail "linked personal Bash settings on AV"

if HOME="$home" XDG_CONFIG_HOME="$home/.config" DOTFILES_DIR="$ROOT" \
  "$ROOT/scripts/link.sh" definitely-not-a-host >/dev/null 2>&1; then
  fail "unknown host unexpectedly succeeded"
fi

echo "link smoke tests passed"
