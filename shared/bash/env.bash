# Environment for Bash logins, interactive shells and remote commands.
export DOTFILES_DIR="${DOTFILES_DIR:-$HOME/dotfiles}"
export DOTFILES_HOST
if ! IFS= read -r DOTFILES_HOST 2>/dev/null < "${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/host"; then
  DOTFILES_HOST=
fi

dotfiles_prepend_path() {
  [[ -d $1 ]] || return 0
  case ":$PATH:" in
    *":$1:"*) ;;
    *) export PATH="$1:$PATH" ;;
  esac
}

if [[ -r "$DOTFILES_DIR/hosts/$DOTFILES_HOST/host.bash" ]]; then
  source "$DOTFILES_DIR/hosts/$DOTFILES_HOST/host.bash"
fi

dotfiles_prepend_path "$HOME/bin"
dotfiles_prepend_path "$HOME/.local/bin"
dotfiles_prepend_path "$HOME/.luarocks/bin"
dotfiles_prepend_path "$HOME/.cargo/bin"
[[ ! -r "$HOME/.cargo/env" ]] || source "$HOME/.cargo/env"
unset -f dotfiles_prepend_path

export CARGO_TARGET_DIR="$HOME/.cargo/target-shared"
export CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=50
if [[ -n ${SSH_CONNECTION:-} ]]; then
  export EDITOR=vim
else
  export EDITOR=nvim
fi

# NVM selects the configured default, including custom and LTS aliases.
export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
if [[ -s "$NVM_DIR/nvm.sh" ]] && ! declare -F nvm >/dev/null; then
  source "$NVM_DIR/nvm.sh"
fi
