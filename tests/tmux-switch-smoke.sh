#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fail() {
  echo "tmux switch smoke test failed: $*" >&2
  exit 1
}

run_case() {
  local choice=$1 sessions=$2 slow_peer=${3:-no} log
  log="$(mktemp)"

  SWITCH_LOG="$log" SWITCH_CHOICE="$choice" SWITCH_SESSIONS="$sessions" \
    SWITCH_SLOW_PEER="$slow_peer" ROOT="$ROOT" zsh -c '
    tmux() {
      print -r -- "tmux $*" >> "$SWITCH_LOG"
      if [[ "$1" == has-session ]]; then return 1; fi
      if [[ "$1 $2 $3" == "list-sessions -F #S" ]]; then print main; fi
      if [[ "$1 $2 $3" == "list-sessions -F #{session_attached}|#{session_name}" ]]; then
        print -r -- "$SWITCH_SESSIONS"
      fi
    }
    fzf() {
      if [[ $SWITCH_SLOW_PEER == yes ]]; then
        local entry
        IFS= read -r entry && [[ $entry == "$SWITCH_CHOICE" ]] || return 1
        for attempt in {1..200}; do
          grep -qx "peer lookup started" "$SWITCH_LOG" && break
          sleep 0.01
        done
        grep -qx "peer lookup started" "$SWITCH_LOG" || return 1
      else
        cat >/dev/null
      fi
      print -r -- "$SWITCH_CHOICE"
    }
    tailscale() {
      [[ $SWITCH_SLOW_PEER == yes ]] || return 0
      case $1 in
        status) printf "100.64.0.1 here user linux -\n100.64.0.2 slow user linux -\n" ;;
        ssh)
          print -r -- "peer lookup started" >> "$SWITCH_LOG"
          for attempt in {1..200}; do
            if grep -qx "tmux switch-client -t main" "$SWITCH_LOG"; then
              print -r -- "switch ran during peer lookup" >> "$SWITCH_LOG"
              return 0
            fi
            sleep 0.01
          done
          print -r -- "peer lookup finished before switch" >> "$SWITCH_LOG"
          ;;
      esac
    }
    timeout() { shift; "$@"; }
    source "$ROOT/shared/bin/tmux-switch"
  '

  printf '%s\n' "$log"
}

log="$(run_case 'local: main' $'0|desktop/work\n1|main')"
switch_line="$(grep -n 'tmux switch-client -t main' "$log" | cut -d: -f1)"
list_line="$(grep -nF 'tmux list-sessions -F #{session_attached}|#{session_name}' "$log" | cut -d: -f1)"
kill_line="$(grep -n 'tmux kill-session -t desktop/work' "$log" | cut -d: -f1)"
[[ "$switch_line" -lt "$list_line" && "$list_line" -lt "$kill_line" ]] \
  || fail "local switch did not prune after switching"
rm -f "$log"

# The slow lookup can finish early only after it sees switch-client run.
log="$(run_case 'local: main' '1|main' yes)"
for ((attempt = 0; attempt < 200; attempt++)); do
  grep -qE 'switch ran during peer lookup|peer lookup finished before switch' "$log" && break
  sleep 0.01
done
grep -qx 'switch ran during peer lookup' "$log" || fail "local switch waited for a slow peer"
rm -f "$log"

log="$(run_case 'desktop: work' $'0|pi/main\n1|desktop/work')"
switch_line="$(grep -n 'tmux switch-client -t desktop/work' "$log" | cut -d: -f1)"
list_line="$(grep -nF 'tmux list-sessions -F #{session_attached}|#{session_name}' "$log" | cut -d: -f1)"
kill_line="$(grep -n 'tmux kill-session -t pi/main' "$log" | cut -d: -f1)"
[[ "$switch_line" -lt "$list_line" && "$list_line" -lt "$kill_line" ]] \
  || fail "remote switch did not prune after switching"
if grep -q 'tmux kill-session -t desktop/work' "$log"; then
  fail "selected remote proxy was pruned"
fi
# Peers absent from PEER_SSH_USER keep the bare hostname as the SSH target.
grep -q 'tailscale ssh desktop -t' "$log" \
  || fail "unmapped peer did not use the bare hostname as its SSH target"
rm -f "$log"

# av is a tagged device: the tailnet policy refuses the local user, so the
# proxy must log in as nvidia while the session name stays "av/main".
log="$(run_case 'av: main' $'1|main')"
grep -q 'tmux new-session -d -s av/main exec tailscale ssh nvidia@av -t -- tmux new -A -s main' "$log" \
  || fail "av proxy did not SSH as nvidia@av"
rm -f "$log"

echo "tmux switch smoke tests passed"
