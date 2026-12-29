# hosts/mac/host.zsh — laptop-only zsh overlay. Sourced before oh-my-zsh.sh.

# laptop-only oh-my-zsh plugins
plugins+=(macos brew battery)

# Avoid GitHub requests during shell startup. Use `omz update` on demand.
zstyle ':omz:update' mode disabled

# Homebrew / macOS toolchain paths
export PATH="/opt/X11/bin:$PATH"
export OPENSSL_ROOT_DIR=/opt/homebrew/opt/openssl@3

# GNU coreutils first on PATH: gives GNU realpath/ls/date/… so CLI behaviour
# matches the Linux hosts, and satisfies tmux-autoreload's `realpath -e` (BSD
# realpath rejects -e, which otherwise aborts the plugin → tpm errors). Guarded
# so it's a no-op when coreutils isn't installed (`brew install coreutils`).
if [[ -d /opt/homebrew/opt/coreutils/libexec/gnubin ]]; then
  export PATH="/opt/homebrew/opt/coreutils/libexec/gnubin:$PATH"
fi

# opencode: its installer appends a hardcoded PATH line to ~/.zshrc, which here
# is the SHARED zshrc symlink — so the Mac-only path leaked onto every host.
# Kept in the laptop overlay instead, and guarded so it's a no-op if uninstalled.
if [[ -d "$HOME/.opencode/bin" ]]; then
  export PATH="$HOME/.opencode/bin:$PATH"
fi

# Homebrew exports FPATH from login shells. Deduplicate inherited entries
# and let Oh My Zsh prepend its cache directory in the same place each time.
typeset -gU fpath
fpath=("$HOME/.docker/completions" /opt/homebrew/share/zsh/site-functions
  "${(@)fpath:#${ZSH_CACHE_DIR:-$ZSH/cache}/completions}")

# --- Tailscale desktop access (laptop only) ---
# Day-to-day: press  C-Space w  inside local tmux to jump to any desktop session.
# `desk`    -> in tmux, opens a fresh DEDICATED purple window (avoids nesting);
#             from a bare shell, recolors THIS window instead.
# `desk -w` -> always opens the fresh dedicated purple window.
desk() {
  local A=/Applications/Alacritty.app/Contents/MacOS/alacritty
  if [[ "$1" == "-w" || -n "$TMUX" ]]; then
    DESK_RECOLOR=0 "$A" --config-file "$HOME/.config/alacritty/desktop.toml" \
      -e "$HOME/.local/bin/desk" >/dev/null 2>&1 &
    disown
  else
    "$HOME/.local/bin/desk"
  fi
}

# --- machine identity (consumed by shared/zsh/zshrc) ---
# blue accent; prompt shows the actual hostname (%m)
export DOTFILES_ACCENT=111
export DOTFILES_ACCENT_HEX="#89b4fa"
# laptop: show the battery segment on the right (only the Mac opts in)
export DOTFILES_SHOW_BATTERY=1
