# shared/tmux/persist-sessions.tmux — OPT-IN snippet, NOT auto-loaded.
#
# Keeps tmux sessions/windows/panes alive across a full reboot or `wsl
# --shutdown` via tmux-resurrect (save/restore) + tmux-continuum (auto-save on a
# timer, auto-restore the moment the server starts — e.g. the systemd `main`
# unit on boot). This is a property of ALWAYS-ON hosts only, so it lives here as
# an inert library file rather than in shared/tmux/tmux.conf: a host opts in with
#   source-file -q ~/.config/tmux/persist-sessions.tmux
# in its hosts/<host>/host.tmux. The mac laptop deliberately never sources it.
# (Same shared-but-selectively-deployed pattern as shared/systemd/tmux-main.service.)
#
# Host overlays are sourced after the custom status bar. Continuum injects
# its save hook into status-right, so it needs the final bar in place.

# setup.sh installs these plugins for hosts that source this file.
set -g @plugin 'tmux-plugins/tmux-resurrect'
set -g @plugin 'tmux-plugins/tmux-continuum'

# Restore captured pane text and nvim sessions, not just the bare layout.
set -g @resurrect-capture-pane-contents 'on'
set -g @resurrect-strategy-nvim 'session'

# Auto-restore when the server starts; auto-save every 15 minutes.
set -g @continuum-restore 'on'
set -g @continuum-save-interval '15'

# TPM does not scan this nested include. Load resurrect first, then continuum.
if-shell '[ -e ~/.config/tmux/plugins/tmux-resurrect/resurrect.tmux ]' \
  "run-shell '~/.config/tmux/plugins/tmux-resurrect/resurrect.tmux >/dev/null 2>&1'"
if-shell '[ -e ~/.config/tmux/plugins/tmux-continuum/continuum.tmux ]' \
  "run-shell '~/.config/tmux/plugins/tmux-continuum/continuum.tmux >/dev/null 2>&1'"
