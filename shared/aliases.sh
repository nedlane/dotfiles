# Interactive aliases and functions shared by Bash and Zsh.

# fuzzy cd into any subdir of $HOME
f() {
  local directory
  directory=$(cd "$HOME" && fd --type d --hidden --exclude .git \
    --exclude node_modules --exclude .cache --exclude .npm --exclude bin --exclude .cargo | fzf) || return
  [[ -n "$directory" ]] && cd -- "$HOME/$directory"
}

# tmux
alias tn="tmux new -s"
alias td="tmux detach"
alias th="${DOTFILES_DIR:-$HOME/dotfiles}/scripts/lib/tmuxHelper.sh"

# misc
alias p3="python3"
alias texpdf="latexmk -pdf"
# Prefer the Compose v2 subcommand everywhere, even where a legacy
# docker-compose shim is muscle-memory.
alias docker-compose="docker compose"

# Claude Code: launch an always-on remote-control session whose title is
# "<host> / <dir>", so every device is identifiable in the claude.ai/code and
# mobile session list. The naming/auth semantics live in the standalone
# shared/bin/claude-launch; `cl` is just the interactive shorthand. An explicit
# --name/-n from the caller wins over the injected title.
cl() {
  "${DOTFILES_DIR:-$HOME/dotfiles}/shared/bin/claude-launch" "$@"
}

# Claude Code via a client's proxy (work engagements). Credentials live in
# ~/.config/claude-work/env — OUTSIDE the dotfiles repo, chmod 600 — and are
# exported only for the launched process, never into the calling shell. On
# first run the function prompts for both values (key input hidden, so it also
# stays out of shell history) and writes the file itself. To rotate or remove:
# edit or delete that file.
clw() {
  local envfile="${XDG_CONFIG_HOME:-$HOME/.config}/claude-work/env"
  if [[ ! -r "$envfile" ]]; then
    echo "clw: first run — storing proxy credentials in $envfile"
    local key url
    printf '%s' 'ANTHROPIC_API_KEY (input hidden): ' >&2
    IFS= read -rs key || return
    printf '\n%s' 'ANTHROPIC_BASE_URL: ' >&2
    IFS= read -r url || return
    if [[ -z "$key" || -z "$url" ]]; then
      echo "clw: both values are required; nothing saved" >&2
      return 1
    fi
    mkdir -p "${envfile%/*}"
    (umask 077; printf 'ANTHROPIC_API_KEY=%s\nANTHROPIC_BASE_URL=%s\n' \
      "$key" "$url" > "$envfile")
  fi
  # Subshell so the secrets are exported only around the exec, not leaked
  # into the interactive shell's environment.
  (
    set -a; source "$envfile"; set +a
    # Keep work sessions isolated from personal CLAUDE.md, settings, and MCPs.
    exec claude --bare --strict-mcp-config --permission-mode auto "$@"
  )
}
