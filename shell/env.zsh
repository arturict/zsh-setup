# Managed by zsh-setup, sourced by zprofile.zsh and zshrc.zsh. Changes here are
# overwritten; put your own settings in ~/.zshrc below the managed block.
#
# This runs for every login and interactive shell, so it must not fork.
# Sourcing nvm.sh used to cost more than the rest of the startup together:
# the default Node.js is now resolved from nvm's alias files, and nvm.sh is
# loaded the first time `nvm` itself is called.

typeset -gU path

export PYENV_ROOT="$HOME/.pyenv"
export NVM_DIR="$HOME/.nvm"
export BUN_INSTALL="$HOME/.bun"

path=("$HOME/.local/bin" $path)
[[ -d "$PYENV_ROOT/bin" ]] && path=("$PYENV_ROOT/bin" $path)

# nvm_ls_current only exists once the real nvm.sh is loaded.
if [[ -s "$NVM_DIR/nvm.sh" ]] && (( ! $+functions[nvm_ls_current] )); then
  () {
    setopt local_options extended_glob

    # A parent shell already selected a version (`nvm use 18`, then `exec zsh`
    # or a new tmux pane): keep it, as loading nvm.sh would.
    if [[ -n ${NVM_BIN-} && $NVM_BIN == "$NVM_DIR"/versions/node/v*/bin && -d $NVM_BIN ]] &&
       (( ${path[(Ie)$NVM_BIN]} )); then
      :
    else
      # Follow default -> lts/* -> lts/<codename> -> vX.Y.Z like `nvm use default`.
      local target=default
      local -i hops
      for (( hops = 0; hops < 8; hops++ )); do
        [[ -r "$NVM_DIR/alias/$target" ]] || break
        target="$(<"$NVM_DIR/alias/$target")"
        target="${target//[[:space:]]/}"
      done

      local -a candidates
      case $target in
        (node|stable)
          candidates=("$NVM_DIR"/versions/node/v*(N/nOn)) ;;
        (v#<->(.<->)#)
          candidates=("$NVM_DIR/versions/node/v${target#v}"(N/) "$NVM_DIR/versions/node/v${target#v}".*(N/nOn)) ;;
      esac

      if (( ! $#candidates )); then
        # Aliases such as "system" or an uninstalled version: let nvm decide.
        source "$NVM_DIR/nvm.sh"
        return
      fi
      export NVM_BIN="$candidates[1]/bin" NVM_INC="$candidates[1]/include/node"
      path=("$NVM_BIN" $path)
    fi

    _artur_load_nvm() {
      unfunction nvm nvm_find_nvmrc
      source "$NVM_DIR/nvm.sh" --no-use
      [[ -o interactive && -r "$NVM_DIR/bash_completion" ]] && source "$NVM_DIR/bash_completion"
      return 0
    }
    nvm() { _artur_load_nvm && nvm "$@" }
    # nvm's README snippet for switching on .nvmrc calls this helper directly.
    nvm_find_nvmrc() { _artur_load_nvm && nvm_find_nvmrc "$@" }
  }
fi

# Keep Bun after nvm so the managed Bun OpenCode binary wins over stale npm shims.
[[ -d "$BUN_INSTALL/bin" ]] && path=("$BUN_INSTALL/bin" $path)
[[ -d "$PYENV_ROOT/shims" ]] && path=("$PYENV_ROOT/shims" $path)
