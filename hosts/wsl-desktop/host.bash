DOTFILES_ACCENT=141
export EUFS_MASTER="$HOME/ros2_ws/src"
if [[ -d /usr/local/cuda-12.9 ]]; then
  dotfiles_prepend_path /usr/local/cuda-12.9/bin
  case ":${LD_LIBRARY_PATH:-}:" in
    *:/usr/local/cuda-12.9/lib64:*) ;;
    *) export LD_LIBRARY_PATH="/usr/local/cuda-12.9/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ;;
  esac
fi
for _dotfiles_windows_path in /mnt/c/Windows /mnt/c/Windows/System32; do
  if [[ -d $_dotfiles_windows_path && ":$PATH:" != *":$_dotfiles_windows_path:"* ]]; then
    export PATH="$PATH:$_dotfiles_windows_path"
  fi
done
unset _dotfiles_windows_path

if [[ $- == *i* ]]; then
  [[ ! -r /opt/ros/humble/setup.bash ]] || source /opt/ros/humble/setup.bash
  [[ ! -r "$HOME/ros2_ws/install/setup.bash" ]] || source "$HOME/ros2_ws/install/setup.bash"
  explorer() { /mnt/c/Windows/explorer.exe "${1:-.}"; return 0; }
  alias open=explorer
  alias eufs="LIBGL_ALWAYS_SOFTWARE=1 ros2 launch eufs_launcher eufs_launcher.launch.py"
  alias tsup='tailscale up --reset --ssh --hostname=desktop'
  unalias cl 2>/dev/null || true # The old local alias shadows the shared function.
  vercel-ned() { npx -y vercel@latest -Q "$HOME/.config/vercel/ned" "$@"; }
  vercel-uqr() { npx -y vercel@latest -Q "$HOME/.config/vercel/uqr" "$@"; }
fi
