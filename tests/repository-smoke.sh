#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

fail() {
  echo "repository smoke test failed: $*" >&2
  exit 1
}

while IFS= read -r script; do
  [[ -x "$script" ]] || fail "$script is not executable"
done < <(find scripts tests shared/bin hosts/mac/bin \
  -name __pycache__ -prune -o \
  -type f \( -name '*.sh' -o -path 'shared/bin/*' -o -path 'hosts/mac/bin/*' \) -print | sort)

if git ls-files | grep -Eq '(^|/)(\.ssh|\.config|\.gitconfig|\.zshrc|\.bashrc|\.bash_profile)(/|$)'; then
  fail "tracked home-directory state found"
fi

for host in mac wsl-desktop minipc minipc2 pi dev1; do
  [[ -f "hosts/$host/host.bash" ]] || fail "missing hosts/$host/host.bash"
  [[ -f "hosts/$host/host.tmux" ]] || fail "missing hosts/$host/host.tmux"
done

git diff --check
echo "repository smoke tests passed"
