#!/usr/bin/env bash
# tmux session IDs such as $0 are literal fixture data.
# shellcheck disable=SC2016
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT

fail() {
  echo "tmux switch smoke test failed: $*" >&2
  exit 1
}

run_case() {
  local choice=$1 sessions=$2 mode=$3 origin=${4:-0}
  log="$fixture/$mode.log"
  menu="$fixture/$mode.menu"
  cache="$fixture/$mode/tmux-switch"

  SWITCH_LOG="$log" SWITCH_MENU="$menu" SWITCH_CHOICE="$choice" SWITCH_SESSIONS="$sessions" \
    SWITCH_MODE="$mode" ROOT="$ROOT" TMUX="test,0,$origin" XDG_CACHE_HOME="$fixture/$mode" zsh -c '
    tmux() {
      print -r -- "tmux $*" >> "$SWITCH_LOG"
      case $1 in
        list-sessions) print -r -- "$SWITCH_SESSIONS" ;;
        new-session) print -r -- "\$3" ;;
      esac
    }
    fzf() {
      if [[ $SWITCH_MODE == slow || $SWITCH_MODE == main ]]; then
        local entry
        IFS= read -r entry && [[ $entry == "local: main" ]] || return 1
        if [[ $SWITCH_MODE == main ]]; then
          IFS= read -r entry && [[ $entry == "desktop: main" ]] || return 1
          IFS= read -r entry && [[ $entry == "desktop: recent" ]] || return 1
        fi
        for attempt in {1..200}; do
          grep -qx "peer lookup started" "$SWITCH_LOG" && break
          sleep 0.01
        done
        grep -qx "peer lookup started" "$SWITCH_LOG" || return 1
      else
        cat > "$SWITCH_MENU"
        grep -Fxq -- "$SWITCH_CHOICE" "$SWITCH_MENU" || return 1
      fi
      print -r -- "$SWITCH_CHOICE"
    }
    tailscale() {
      case $1 in
        status)
          printf "100.64.0.1 here user linux -\n"
          case $SWITCH_MODE in
            slow) printf "100.64.0.2 slow user linux -\n" ;;
            cached|aged|main)
              printf "100.64.0.2 desktop user linux -\n100.64.0.3 pi user linux offline,\n"
              ;;
            cold) printf "100.64.0.2 av user linux -\n" ;;
          esac
          ;;
        ssh)
          print -r -- "peer query $2" >> "$SWITCH_LOG"
          if [[ $SWITCH_MODE == slow || $SWITCH_MODE == main ]]; then
            print -r -- "peer lookup started" >> "$SWITCH_LOG"
            local target=0
            [[ $SWITCH_MODE == main ]] && target=3
            for attempt in {1..200}; do
              if grep -Fxq "tmux switch-client -c /dev/pts/42 -t \$$target" "$SWITCH_LOG"; then
                print -r -- "switch ran during peer lookup" >> "$SWITCH_LOG"
                return 0
              fi
              sleep 0.01
            done
            print -r -- "peer lookup finished before switch" >> "$SWITCH_LOG"
          elif [[ $SWITCH_MODE == cold ]]; then
            printf "new work\nproxy/main\n"
          elif [[ $SWITCH_MODE == aged ]]; then
            printf "main\nrecent\nnewly opened\n"
          fi
          ;;
      esac
    }
    timeout() { shift; "$@"; }
    source "$ROOT/shared/bin/tmux-switch" /dev/pts/42
  '
}

assert_switched_during_lookup() {
  local attempt
  for ((attempt = 0; attempt < 200; attempt++)); do
    grep -qE 'switch ran during peer lookup|peer lookup finished before switch' "$log" && break
    sleep 0.01
  done
  grep -qx 'switch ran during peer lookup' "$log" || fail "switch waited for a slow peer"
}

# The slow lookup can finish early only after it sees switch-client run.
run_case 'local: main' '$0||main' slow
assert_switched_during_lookup

# The default session and its aged snapshot must arrive before its own SSH
# query returns. The shortcut can start main without starting named sessions.
aged_timestamp=$(TZ=UTC zsh -fc 'zmodload zsh/datetime; strftime "%Y%m%d%H%M.%S" $(( EPOCHSECONDS - 120 ))')
mkdir -p "$fixture/main/tmux-switch"
printf 'recent\n' > "$fixture/main/tmux-switch/desktop"
TZ=UTC touch -t "$aged_timestamp" "$fixture/main/tmux-switch/desktop"
run_case 'desktop: main' '$0||main' main
assert_switched_during_lookup
grep -Fq 'new-session\ -A\ -s\ main' "$log" || fail "default shortcut cannot start main"

# A warm proxy is selectable from tmux itself. Leaving a different proxy
# schedules cleanup rather than killing its connection on the switch path.
run_case 'desktop: work' $'$0||main\n$1|1|pi/main\n$2|1|desktop/work' warm 1
grep -Fq 'switch-client -c /dev/pts/42 -t $2 ; run-shell -b -d 300' "$log" \
  || fail "warm proxy did not switch directly and schedule cleanup"
grep -Fq -- '/shared/bin/tmux-switch --expire \$1' "$log" \
  || fail "expiry did not use the switcher and outgoing proxy"
grep -q '^tmux new-session' "$log" && fail "warm proxy opened another connection"

# Fresh snapshots already list sessions before a fresh SSH probe. Merge
# their rows with connected proxies and suppress duplicates.
mkdir -p "$fixture/cached/tmux-switch"
printf 'work\nother\n' > "$fixture/cached/tmux-switch/desktop"
run_case 'local: main' $'$0||main\n$2|1|desktop/work' cached
[[ $(grep -Fxc 'desktop: work' "$menu") == 1 ]] || fail "duplicate connected proxy"
grep -Fxq 'desktop: other' "$menu" || fail "cached session missing"
grep -q '^peer query desktop' "$log" && fail "refetched a fresh snapshot"

# The refresh adds new sessions without repeating default or cached rows.
mkdir -p "$fixture/aged/tmux-switch"
printf 'main\nrecent\n' > "$fixture/aged/tmux-switch/desktop"
TZ=UTC touch -t "$aged_timestamp" "$fixture/aged/tmux-switch/desktop"
run_case 'local: main' '$0||main' aged
[[ $(grep -Fxc 'desktop: main' "$menu") == 1 ]] || fail "duplicate default session"
[[ $(grep -Fxc 'desktop: recent' "$menu") == 1 ]] || fail "duplicate cached session"
grep -Fxq 'desktop: newly opened' "$menu" || fail "new session missing from refresh"
grep -q '^pi:' "$menu" && fail "offline peer appeared in the menu"

# Expired lists are replaced. The tagged peer uses its vendor login and
# the remote command attaches to the exact session name, including spaces.
mkdir -p "$fixture/cold/tmux-switch"
printf 'old work\n' > "$fixture/cold/tmux-switch/av"
touch -t 200001010000 "$fixture/cold/tmux-switch/av"
run_case 'av: new work' '$0||main' cold
grep -Fxq 'peer query nvidia@av' "$log" || fail "remote query used the wrong login"
grep -Fq 'tailscale ssh nvidia@av -t' "$log" || fail "proxy used the wrong login"
grep -Fq '/usr/bin/env zsh -fc' "$log" || fail "proxy loaded shell startup files"
grep -Fq 'Connecting\ to\ av' "$log" || fail "cold proxy did not show connection feedback"
grep -Fq 'attach-session' "$log" || fail "proxy can recreate a session from a stale list"
grep -Fxq 'tmux switch-client -c /dev/pts/42 -t $3' "$log" || fail "cold proxy did not switch"
grep -Fxq 'new work' "$cache/av" || fail "fresh results were not cached"
grep -Eq '^av: (old work|proxy/main)$' "$menu" && fail "expired or proxy row appeared"

echo "tmux switch smoke tests passed"
