# Resume one persistent workspace for interactive remote shells (not inside VS Code).
if [[ -o interactive && -n ${SSH_CONNECTION:-} && -z ${TMUX:-} && ${TERM:-} != dumb && ${TERM_PROGRAM:-} != vscode && -z ${VSCODE_IPC_HOOK_CLI:-} ]]; then
  # tmux refuses to start when this host has no terminfo entry for the client's
  # TERM (for example xterm-ghostty), so fall back to a common one. If tmux still
  # fails, keep the plain shell instead of closing the SSH session.
  infocmp "$TERM" >/dev/null 2>&1 || export TERM=xterm-256color
  tmux new-session -A -s main && exit
fi
