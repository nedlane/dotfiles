DOTFILES_ACCENT=111
if [[ -x /opt/homebrew/bin/brew && ${HOMEBREW_PREFIX:-} != /opt/homebrew ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv bash)"
fi
dotfiles_prepend_path /opt/homebrew/bin
dotfiles_prepend_path /opt/homebrew/sbin
dotfiles_prepend_path /opt/local/sbin
dotfiles_prepend_path /opt/local/bin
dotfiles_prepend_path /opt/X11/bin
dotfiles_prepend_path /opt/homebrew/opt/coreutils/libexec/gnubin
dotfiles_prepend_path "$HOME/.opencode/bin"
export OPENSSL_ROOT_DIR=/opt/homebrew/opt/openssl@3
if [[ -d "$HOME/.dotnet/tools" && ":$PATH:" != *":$HOME/.dotnet/tools:"* ]]; then
  export PATH="$PATH:$HOME/.dotnet/tools"
fi

if [[ $- == *i* ]]; then
  desk() {
    local alacritty=/Applications/Alacritty.app/Contents/MacOS/alacritty
    if [[ ${1:-} == -w || -n ${TMUX:-} ]]; then
      DESK_RECOLOR=0 "$alacritty" --config-file "$HOME/.config/alacritty/desktop.toml" \
        -e "$HOME/.local/bin/desk" >/dev/null 2>&1 &
      disown
    else
      "$HOME/.local/bin/desk"
    fi
  }
fi
