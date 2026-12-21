# Managed by zsh-setup, sourced from ~/.zshrc. Changes here are overwritten; put
# your own settings in ~/.zshrc below the managed block.
#
# Every terminal, tmux pane and `exec zsh` runs this file, so it starts no
# processes once its caches are warm. Oh My Zsh serves as a plugin library only:
# the parts in use are sourced directly, its framework (oh-my-zsh.sh) is not.

_artur_dir="$HOME/.config/artur-zsh-setup"
_artur_source() { [[ -r $1 ]] && source "$1" }

# SSH logins continue in tmux. This comes first, so that they do not load the
# whole configuration once outside tmux and again inside it.
_artur_source "$_artur_dir/tmux-auto.zsh"

# Nothing below may print or read input before the first prompt.
_artur_source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"

_artur_source "$_artur_dir/env.zsh"

export ZSH="${ZSH:-$HOME/.oh-my-zsh}"
export ZSH_CUSTOM="${ZSH_CUSTOM:-$ZSH/custom}"
export ZSH_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/artur-zsh-setup"
export EDITOR="${EDITOR:-vim}" PAGER="${PAGER:-less}" LESS="${LESS:--R}"

HISTFILE="${XDG_STATE_HOME:-$HOME/.local/state}/zsh/history"
HISTSIZE=50000
SAVEHIST=50000

[[ -d $ZSH_CACHE_DIR && -d ${HISTFILE:h} ]] || mkdir -p "$ZSH_CACHE_DIR" "${HISTFILE:h}"

# _artur_init NAME SIGNATURE COMMAND [ARGS...]
# Source the shell code COMMAND prints. The output is cached until the binary's
# mtime or SIGNATURE changes. The first cache line records both, because a
# package update can install a binary that is older than the cache file.
zmodload -F zsh/stat b:zstat
_artur_init() {
  local cache="$ZSH_CACHE_DIR/$1.zsh" bin=${commands[$3]-} header= output
  local -a mtime
  [[ -n $bin ]] && zstat -A mtime +mtime -- "$bin" 2>/dev/null || return 1
  [[ -r $cache ]] && IFS= read -r header <"$cache"
  if [[ $header != "# $bin $mtime[1] $2" ]]; then
    output="$("$bin" "${@:4}" 2>/dev/null)" && [[ -n $output ]] || return 1
    print -r -- "# $bin $mtime[1] $2"$'\n'"$output" >|"$cache.$$" && mv -f -- "$cache.$$" "$cache"
  fi
  source "$cache"
}

# --- Options -----------------------------------------------------------------

setopt AUTO_CD AUTO_PUSHD PUSHD_IGNORE_DUPS PUSHD_MINUS
setopt ALWAYS_TO_END COMPLETE_IN_WORD
setopt EXTENDED_HISTORY SHARE_HISTORY HIST_FIND_NO_DUPS HIST_IGNORE_ALL_DUPS
setopt HIST_IGNORE_SPACE HIST_REDUCE_BLANKS HIST_VERIFY
setopt INTERACTIVE_COMMENTS LONG_LIST_JOBS
unsetopt BEEP FLOW_CONTROL
WORDCHARS=''

# --- Completion --------------------------------------------------------------

typeset -gU fpath
fpath=(
  "$_artur_dir/completions"
  $fpath
  "$ZSH_CUSTOM/plugins/zsh-completions/src"(N/)
)

# A full compinit reads every completion file. Do that only when a directory on
# fpath changed since the dump was written, or when fpath itself changed.
export ZSH_COMPDUMP="$ZSH_CACHE_DIR/zcompdump-$ZSH_VERSION"
autoload -Uz compinit
() {
  local dir stale= seen=
  [[ -r $ZSH_COMPDUMP.fpath ]] && IFS= read -r seen <"$ZSH_COMPDUMP.fpath"
  [[ -s $ZSH_COMPDUMP && $seen == "$fpath" ]] || stale=1
  for dir in $fpath; do
    [[ $dir -nt $ZSH_COMPDUMP ]] && stale=1
  done
  if [[ -n $stale ]]; then
    # Without content, compinit rebuilds the dump even if the file count matches.
    : >|"$ZSH_COMPDUMP"
    compinit -i -d "$ZSH_COMPDUMP"
    print -r -- "$fpath" >|"$ZSH_COMPDUMP.fpath"
    zcompile "$ZSH_COMPDUMP" 2>/dev/null
  else
    compinit -C -d "$ZSH_COMPDUMP"
  fi
}
# Tools such as nvm and the AWS CLI only ship bash completions.
autoload -Uz +X bashcompinit && bashcompinit

_artur_init dircolors '' dircolors -b

zstyle ':completion:*' matcher-list 'm:{[:lower:][:upper:]}={[:upper:][:lower:]}' 'r:|=*' 'l:|=* r:|=*'
zstyle ':completion:*' menu no # fzf-tab draws the menu
zstyle ':completion:*' group-name ''
zstyle ':completion:*' special-dirs true
zstyle ':completion:*' use-cache yes
zstyle ':completion:*' cache-path "$ZSH_CACHE_DIR/completion"
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':completion:*:descriptions' format '[%d]'
zstyle ':completion:*:warnings' format 'no matches for: %d'
zstyle ':completion:*:git-checkout:*' sort false
zstyle ':completion:*:*:*:*:processes' command 'ps -u $USERNAME -o pid,user,comm -w -w'
zstyle ':fzf-tab:*' switch-group ',' '.'
() {
  local viewer=cat
  (( $+commands[bat] )) && viewer='bat --style=numbers --color=always'
  (( $+commands[batcat] )) && viewer='batcat --style=numbers --color=always'
  zstyle ':fzf-tab:complete:*:*' fzf-preview \
    "if [[ -d \$realpath ]]; then command ls -A --color=always \$realpath; elif [[ -f \$realpath ]]; then $viewer \$realpath; fi"
}

# --- Plugins -----------------------------------------------------------------

# Aliases and helpers from Oh My Zsh. The prompt functions in lib/git.zsh stay
# idle because Powerlevel10k brings its own.
zstyle ':omz:alpha:lib:git' async-prompt no
autoload -Uz is-at-least add-zsh-hook
for _artur_file in lib/functions lib/git lib/directories lib/key-bindings lib/termsupport \
                   plugins/git/git.plugin plugins/colored-man-pages/colored-man-pages.plugin; do
  _artur_source "$ZSH/$_artur_file.zsh"
done
unset _artur_file

_artur_source /etc/zsh_command_not_found

# `z` and `zi`; `j` and `ji` are the names autojump users know.
if _artur_init zoxide '' zoxide init zsh; then
  alias j='z' ji='zi'
fi

# fzf-tab needs compinit before it and has to come before the plugins that wrap
# widgets. Syntax highlighting comes after those, history search last.
_artur_source "$ZSH_CUSTOM/plugins/fzf-tab/fzf-tab.plugin.zsh"

# Ctrl-R, Ctrl-T, Alt-C and `**<Tab>`, which hands every other <Tab> to fzf-tab
# and so has to follow it. Ubuntu's fzf ships its integration as example files;
# fzf from elsewhere prints it since 0.48.
if _artur_source /usr/share/doc/fzf/examples/key-bindings.zsh; then
  _artur_source /usr/share/doc/fzf/examples/completion.zsh
else
  _artur_init fzf '' fzf --zsh
fi

# By default zsh-autosuggestions re-wraps every widget before each prompt, which
# cost about 60 ms per prompt. Bind once at the first prompt instead.
ZSH_AUTOSUGGEST_MANUAL_REBIND=1
_artur_source "$ZSH_CUSTOM/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh"
_artur_source "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
if _artur_source "$ZSH/plugins/history-substring-search/history-substring-search.zsh"; then
  bindkey '^[[A' history-substring-search-up
  bindkey '^[OA' history-substring-search-up
  bindkey '^[[B' history-substring-search-down
  bindkey '^[OB' history-substring-search-down
fi

# --- Tools -------------------------------------------------------------------

if (( $+commands[pyenv] )); then
  () {
    # The output also lists the `sh-` commands of pyenv plugins.
    local -a plugins=("$PYENV_ROOT"/plugins/*(N/:t))
    _artur_init pyenv "$plugins" pyenv init - --no-push-path --no-rehash zsh

    # Rehash in the background, and only when a Python version gained or lost
    # executables since the shims were written.
    local -a newest_bin=("$PYENV_ROOT"/versions/*/bin(N/om[1]))
    if (( $#newest_bin )) && [[ $newest_bin[1] -nt $PYENV_ROOT/shims ]]; then
      command pyenv rehash &>/dev/null &!
    fi
  }
fi

_artur_source "$_artur_dir/aliases.zsh"

# --- Prompt ------------------------------------------------------------------

_artur_source "$ZSH_CUSTOM/themes/powerlevel10k/powerlevel10k.zsh-theme"
_artur_source "$HOME/.p10k.zsh"

# Personal files in ~/.oh-my-zsh/custom keep working without the framework.
for _artur_file in "$ZSH_CUSTOM"/*.zsh(N); do source "$_artur_file"; done
unset _artur_file
