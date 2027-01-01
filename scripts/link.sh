#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Safe multi-host dotfiles linker.
# Detects the host (or takes one as $1), records it, and symlinks the shared
# config + this host's overlay into place, replacing managed targets.
#
#   ./scripts/link.sh              # auto-detect host
#   ./scripts/link.sh wsl-desktop  # force a host
# ---------------------------------------------------------------------------
set -euo pipefail

DIR="${DOTFILES_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles"
source "$DIR/scripts/lib/host.sh"
changed=0

# --- detect host -----------------------------------------------------------
host="${1:-$(dotfiles_detect_host)}"
if [[ ! -d "$DIR/hosts/$host" ]]; then
  echo "Unknown host '$host' — no such dir: $DIR/hosts/$host" >&2
  exit 1
fi

# --- profile ---------------------------------------------------------------
# Every host shares the shell, tmux and nvim config. The profile only governs
# the shared gitconfig: "full" hosts (mac, wsl-desktop) link it; "minimal"
# hosts (the homelab boxes) skip it, because it enables SSH commit signing
# with a key they don't have, which would break their commits. Override with
# DOTFILES_PROFILE=full|minimal.
case "$host" in
  mac|wsl-desktop) profile=full ;;
  *)               profile=minimal ;;
esac
profile="${DOTFILES_PROFILE:-$profile}"

mkdir -p "$CFG"
echo "profile: $profile"
printf '%s\n' "$host" > "$CFG/host"
echo "host: $host"
echo

link_one() {
  local src="$1" dst="$2"
  [ -e "$src" ] || { echo "skip (no source): ${src#"$DIR"/}"; return; }
  mkdir -p "$(dirname "$dst")"

  if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
    echo "ok        ${dst#"$HOME"/}"
    return
  fi
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    rm -rf -- "$dst"
    echo "replaced  ${dst#"$HOME"/}"
  fi
  ln -s "$src" "$dst"
  changed=1
  echo "linked    ${dst#"$HOME"/}"
}

# Install managed sources around existing Bash settings. The first source
# handles SSH commands before distro .bashrc files return early. Login shells
# keep using the existing .profile or .bash_login when present.
link_bash() {
  local rc="$HOME/.bashrc" profile="$HOME/.bash_profile" staged source_path
  local rc_marker='# nedlane/dotfiles Bash startup'
  local profile_marker='# nedlane/dotfiles Bash login'

  if ! grep -Fxq "$rc_marker" "$rc" 2>/dev/null; then
    staged=$(mktemp)
    {
      printf '%s\n' "$rc_marker"
      printf -v source_path '%q' "$DIR"
      printf "export DOTFILES_DIR=\${DOTFILES_DIR:-%s}\n" "$source_path"
      printf -v source_path '%q' "$DIR/shared/bash/env.bash"
      printf 'if [[ $- != *i* ]]; then source %s; fi\n\n' "$source_path"
      if [[ -r "$rc" ]]; then cat "$rc"; fi
      printf -v source_path '%q' "$DIR/shared/bash/bashrc"
      printf '\nsource %s\n' "$source_path"
    } > "$staged"
    cat "$staged" > "$rc"
    rm -f -- "$staged"
    changed=1
    echo "updated   .bashrc"
  fi

  if [[ ! -e "$profile" && ! -L "$profile" && -r "$HOME/.bash_login" ]]; then
    profile="$HOME/.bash_login"
  fi
  if ! grep -Fxq "$profile_marker" "$profile" 2>/dev/null; then
    if [[ ! -e "$profile" && ! -L "$profile" ]]; then
      cat > "$profile" <<'BASH'
if [[ -r "$HOME/.profile" ]]; then source "$HOME/.profile"; fi
BASH
    fi
    {
      printf '\n%s\n' "$profile_marker"
      printf -v source_path '%q' "$DIR"
      printf "export DOTFILES_DIR=\${DOTFILES_DIR:-%s}\n" "$source_path"
      printf -v source_path '%q' "$DIR/shared/bash/login.bash"
      printf 'source %s\n' "$source_path"
    } >> "$profile"
    changed=1
    echo "updated   ${profile##*/}"
  fi
}

# --- shell + tmux + editor -------------------------------------------------
if [[ "$host" == av ]]; then
  link_one "$DIR/shared/zsh/zshrc" "$HOME/.zshrc"
  link_one "$DIR/shared/p10k.zsh" "$HOME/.p10k.zsh"
else
  link_bash
fi
link_one "$DIR/shared/tmux/tmux.conf" "$HOME/.config/tmux/tmux.conf"
# Inert helper: only the always-on hosts' overlays `source-file` it (mac never
# does), so linking it everywhere is harmless — it does nothing unless sourced.
link_one "$DIR/shared/tmux/persist-sessions.tmux" "$HOME/.config/tmux/persist-sessions.tmux"
# A stray ~/.tmux.conf would shadow the XDG path above — move it aside.
if [ -e "$HOME/.tmux.conf" ] && [ ! -L "$HOME/.tmux.conf" ]; then
  rm -- "$HOME/.tmux.conf"
  changed=1
  echo "removed .tmux.conf (was shadowing XDG tmux.conf)"
fi
link_one "$DIR/shared/nvim"           "$HOME/.config/nvim"
# Global Git ignore — Git auto-reads this XDG path regardless of profile, so
# even minimal hosts (which skip the shared gitconfig) get the ignore rules.
link_one "$DIR/shared/git/ignore"     "${XDG_CONFIG_HOME:-$HOME/.config}/git/ignore"

# --- private agent configuration ------------------------------------------
# Personal policy and skills have one owner. Public-only installs skip it.
orchestrator_dir="${ORCHESTRATOR_DIR:-$HOME/projects/orchestrator}"
if [[ -f "$orchestrator_dir/scripts/deploy.py" ]]; then
  python3 "$orchestrator_dir/scripts/deploy.py" --host "$host" --apply
else
  echo "skip (private orchestrator absent): agent instructions and skills"
fi

# --- git (full profile only) -----------------------------------------------
# The shared gitconfig turns on SSH commit signing with a key the homelab
# boxes don't have; linking it there would break their commits.
if [[ "$profile" == full ]]; then
  link_one "$DIR/shared/git/gitconfig" "$HOME/.gitconfig"
else
  echo "skip (minimal profile): .gitconfig"
fi

# --- host overlay ----------------------------------------------------------
# Shell overlays are sourced directly using the host profile.
link_one "$DIR/hosts/$host/host.tmux" "$CFG/host.tmux"
[ -e "$DIR/hosts/$host/gitconfig" ] && link_one "$DIR/hosts/$host/gitconfig" "$CFG/gitconfig.host"

# --- shared CLI tools (all hosts) ------------------------------------------
# The `prefix w` switcher (and any future shared/bin tools), linked per-file
# into ~/.local/bin (which holds other machine-local tools, so we don't symlink
# the whole dir).
for tool in "$DIR"/shared/bin/*; do
  link_one "$tool" "$HOME/.local/bin/$(basename "$tool")"
done

# --- always-on hosts: tmux server at boot -----------------------------------
# Every host except the mac sources persist-sessions.tmux (resurrect +
# continuum), and pairs it with a user unit that starts the tmux server at
# boot — so continuum's restore runs detached, before anyone ssh'es in.
# Enable once per host: systemctl --user daemon-reload && systemctl --user enable --now tmux-main
if [[ "$host" != mac ]]; then
  link_one "$DIR/shared/systemd/user/tmux-main.service" \
    "$HOME/.config/systemd/user/tmux-main.service"
fi

# --- mac-only extras -------------------------------------------------------
if [[ "$host" == mac ]]; then
  link_one "$DIR/hosts/mac/alacritty" "$HOME/.config/alacritty"
  link_one "$DIR/hosts/mac/kitty" "$HOME/.config/kitty"
  # Tailscale desktop-access convenience commands (Mac client only).
  for tool in desk desk-attach kitty-tmux-main; do
    link_one "$DIR/hosts/mac/bin/$tool" "$HOME/.local/bin/$tool"
  done
fi

echo
if [[ "$changed" == 1 ]]; then
  echo "Managed configuration updated."
else
  echo "All links already in place."
fi
