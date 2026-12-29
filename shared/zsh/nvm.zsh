# Put a plain installed default on PATH without starting NVM. NVM still
# handles named aliases, LTS aliases and any other configuration it manages.
export NVM_DIR="$HOME/.nvm"
[[ -s "$NVM_DIR/nvm.sh" ]] || return 0

if (( ! $+functions[nvm] )); then
  # nvm_ls is also called directly by NVM's installed-version completion.
  function nvm nvm_ls {
    local command_name=$0
    source "$NVM_DIR/nvm.sh" --no-use || return
    "$command_name" "$@"
  }
fi

() {
  emulate -L zsh
  local wanted version directory entry config
  local -a keep_path keep_manpath
  [[ -r "$NVM_DIR/alias/default" && ${NVM_SYMLINK_CURRENT:-} != true ]] || return 1
  [[ -z ${PREFIX:-}${NPM_CONFIG_PREFIX:-}${npm_config_prefix:-}${NPM_CONFIG_USERCONFIG:-} ]] || return 1
  for config in "$HOME/.npmrc" "$PWD/.npmrc"; do
    if [[ -r "$config" ]] && grep -Eq '^[[:space:]]*(prefix|globalconfig)[[:space:]]*=' "$config"; then
      return 1
    fi
  done
  wanted=$(<"$NVM_DIR/alias/default")
  [[ -n $wanted && ! -e "$NVM_DIR/alias/$wanted" ]] || return 1
  if [[ $wanted != node ]]; then
    wanted=${wanted#v}
    [[ $wanted == <-> || $wanted == <->.<-> || $wanted == <->.<->.<-> ]] || return 1
    [[ $wanted != 0 && $wanted != 0.* ]] || return 1
  fi

  # NVM installs stable releases under versions/node. Let NVM handle legacy
  # installs and nonstandard versions when they cannot use this path.
  for directory in "$NVM_DIR"/versions/node/v*(NnOn/); do
    version=${directory:t}
    if [[ $wanted == node || $version == "v$wanted" || $version == "v$wanted".* ]]; then
      [[ $version == v<->.<->.<-> && -x "$directory/bin/node" ]] || return 1
      for entry in "${path[@]}"; do
        [[ $entry == "$NVM_DIR"/versions/*/*/bin || $entry == "$NVM_DIR"/v*/bin ]] || keep_path+=("$entry")
      done
      path=("$directory/bin" "${keep_path[@]}")
      export PATH NVM_BIN="$directory/bin" NVM_INC="$directory/include/node"
      if (( $+commands[manpath] )); then
        for entry in "${manpath[@]}"; do
          [[ $entry == "$NVM_DIR"/versions/*/*/share/man || $entry == "$NVM_DIR"/v*/share/man ]] || keep_manpath+=("$entry")
        done
        # A trailing separator preserves the system manual search path.
        manpath=("$directory/share/man" "${keep_manpath[@]:-}")
        export MANPATH
      fi
      return 0
    fi
  done
  return 1
} || {
  source "$NVM_DIR/nvm.sh"
  nvm use --silent default >/dev/null
}
