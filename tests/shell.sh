#!/usr/bin/env bash
# Checks an installed setup from the user's point of view, in a real terminal.
# Run it as the user whose shell was set up: bash tests/shell.sh
set -uo pipefail

failures=0

in_shell() {
  # `script` provides the terminal that line editor widgets need.
  script -qec "zsh -ic $(printf '%q' "$1")" /dev/null </dev/null 2>&1 | tr -d '\r'
}

check() {
  local label="$1" code="$2" expected="$3" output
  output="$(in_shell "$code")"
  if [[ "$output" == *"$expected"* ]]; then
    printf 'ok    %s\n' "$label"
  else
    printf 'FAIL  %s\n      expected: %s\n      got: %s\n' "$label" "$expected" "${output:0:600}"
    failures=$((failures + 1))
  fi
}

in_shell 'exit' >/dev/null # fill the caches

output="$(in_shell 'exit')"
if [[ -z "$output" ]]; then
  printf 'ok    a start prints nothing\n'
else
  printf 'FAIL  a start prints: %s\n' "${output:0:600}"
  failures=$((failures + 1))
fi

dump="$(in_shell 'print -r -- $ZSH_COMPDUMP')"
before="$(stat -c %y "$dump")"
in_shell 'exit' >/dev/null
if [[ -n "$before" && "$before" == "$(stat -c %y "$dump")" ]]; then
  printf 'ok    completion dump is reused\n'
else
  printf 'FAIL  every start rebuilds the completion dump\n'
  failures=$((failures + 1))
fi

check 'completion is ready' 'print -r -- "git=${_comps[git]}"' 'git=_git'
check 'prompt is Powerlevel10k' 'print -r -- "p10k=${+functions[p10k]}"' 'p10k=1'
check 'Tab opens fzf completion' 'bindkey "^I"' 'fzf-completion'
check 'other completions go to fzf-tab' 'print -r -- "$fzf_default_completion"' 'fzf-tab-complete'
check 'Ctrl-R searches the history' 'bindkey "^R"' 'fzf-history-widget'
check 'Up searches by prefix' 'bindkey "^[[A"' 'history-substring-search-up'
check 'suggestions are loaded' 'print -r -- "suggest=${+functions[_zsh_autosuggest_start]}"' 'suggest=1'
check 'highlighting is loaded' 'print -r -- "highlight=${+functions[_zsh_highlight]}"' 'highlight=1'
check 'git aliases exist' 'print -r -- "gst=${aliases[gst]}"' 'gst=git status'
check 'history is written to the state directory' 'print -r -- $HISTFILE' '/.local/state/zsh/history'
check 'PATH has no duplicates' 'unique=(${(u)path}); print -r -- "dup=$(( $#path - $#unique ))"' 'dup=0'

if [[ -s "$HOME/.nvm/nvm.sh" ]]; then
  check 'node works before nvm is loaded' 'node --version >/dev/null && print -r -- "nvm=${+functions[nvm_ls_current]}"' 'nvm=0'
  check 'nvm loads on first use' 'nvm --version >/dev/null && print -r -- "nvm=${+functions[nvm_ls_current]}"' 'nvm=1'
fi
if command -v zoxide >/dev/null; then
  # In a database of its own, so that the user's directories stay as they are.
  jump_db="$(mktemp -d)"
  check 'j jumps to directories' \
    "export _ZO_DATA_DIR=$jump_db; zoxide add /usr/share && j share && print -r -- \"at=\$PWD\"" 'at=/usr/share'
  rm -rf -- "${jump_db:?}"
fi

# A new completion file has to be picked up although the dump is cached.
completions="$HOME/.config/artur-zsh-setup/completions"
printf '#compdef zsh-setup-probe\n' >"$completions/_zsh_setup_probe"
check 'new completions are found' 'print -r -- "probe=${_comps[zsh-setup-probe]}"' 'probe=_zsh_setup_probe'
rm -f "$HOME/.config/artur-zsh-setup/completions/_zsh_setup_probe"

# Generous for shared CI machines; it catches a tool loading on every start.
budget_ms="${STARTUP_BUDGET_MS:-400}"
in_shell 'exit' >/dev/null
times=()
for _ in 1 2 3 4 5 6 7; do
  start="$(date +%s%N)"
  in_shell 'exit' >/dev/null
  times+=("$((($(date +%s%N) - start) / 1000000))")
done
mapfile -t times < <(printf '%s\n' "${times[@]}" | sort -n)
if ((times[3] <= budget_ms)); then
  printf 'ok    start takes %s ms (median of 7, budget %s)\n' "${times[3]}" "$budget_ms"
else
  printf 'FAIL  start takes %s ms (median of 7, budget %s)\n' "${times[3]}" "$budget_ms"
  failures=$((failures + 1))
fi

((failures == 0))
