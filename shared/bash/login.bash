# Some platforms source ~/.bashrc from their login profile. Use the same
# interactive startup where the existing profile does not already do so.
if [[ $- == *i* ]]; then
  if [[ -z ${_dotfiles_bash_interactive:-} && -r "$HOME/.bashrc" ]]; then
    source "$HOME/.bashrc"
  fi
else
  source "${DOTFILES_DIR:-$HOME/dotfiles}/shared/bash/env.bash"
fi
