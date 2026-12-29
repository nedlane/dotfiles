#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT

mkdir -p "$fixture/.nvm/alias"
for version in v24.9.0 v24.10.0 v26.3.0; do
  mkdir -p "$fixture/.nvm/versions/node/$version/bin"
  printf '#!/bin/sh\nexit 0\n' > "$fixture/.nvm/versions/node/$version/bin/node"
  chmod +x "$fixture/.nvm/versions/node/$version/bin/node"
done
cat > "$fixture/.nvm/nvm.sh" <<'ZSH'
print -r -- "loaded ${1:-auto}" >> "$HOME/nvm-events"
nvm() {
  print -r -- "called $*" >> "$HOME/nvm-events"
}
nvm_ls() {
  print -r -- "listed versions" >> "$HOME/nvm-events"
}
ZSH

check_fast() {
  printf '%s\n' "$1" > "$fixture/.nvm/alias/default"
  HOME="$fixture" EXPECTED="$2" ROOT="$ROOT" zsh -fc '
    path=("$HOME/.nvm/versions/node/v24.9.0/bin" "${path[@]}")
    source "$ROOT/shared/zsh/nvm.zsh"
    [[ ! -e "$HOME/nvm-events" &&
      $(command -v node) == "$NVM_DIR/versions/node/$EXPECTED/bin/node" &&
      $NVM_BIN == "$path[1]" &&
      $NVM_INC == "${NVM_BIN:h}/include/node" ]] || exit 1
    [[ "$EXPECTED" == v24.9.0 || "${(M)path:#$NVM_DIR/versions/node/v24.9.0/bin}" == "" ]] || exit 2
  '
}

check_fast 24 v24.10.0
check_fast v24.9.0 v24.9.0
check_fast node v26.3.0

HOME="$fixture" ROOT="$ROOT" zsh -fc '
  source "$ROOT/shared/zsh/nvm.zsh"
  nvm current && nvm_ls
'
[[ $(cat "$fixture/nvm-events") == $'loaded --no-use\ncalled current\nlisted versions' ]]
rm -f "$fixture/nvm-events"

printf 'lts/*\n' > "$fixture/.nvm/alias/default"
HOME="$fixture" ROOT="$ROOT" zsh -fc 'source "$ROOT/shared/zsh/nvm.zsh"'
[[ $(cat "$fixture/nvm-events") == $'loaded auto\ncalled use --silent default' ]]

echo "Zsh NVM smoke tests passed"
