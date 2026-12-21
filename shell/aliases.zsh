# Managed by zsh-setup, sourced by zshrc.zsh. Changes here are overwritten; put
# your own aliases in ~/.zshrc below the managed block.
# Git aliases (gst, gco, gp, ...) come from the Oh My Zsh git plugin.

alias reload='exec zsh'

# Without arguments, list everything with timestamps instead of the last 16.
history() { fc -El "${@:-1}" }

take() { mkdir -p -- "$1" && cd -- "$1" }

# Better defaults, where the tool is installed. Ubuntu renames bat and fd.
if (( $+commands[eza] )); then
  alias ls='eza --group-directories-first'
else
  alias ls='ls --color=auto'
fi
alias grep='grep --color=auto'
alias diff='diff --color=auto'
alias rg='rg --smart-case'
alias rgi='rg --ignore-case'
(( $+commands[batcat] && ! $+commands[bat] )) && alias bat='batcat'
(( $+commands[fdfind] && ! $+commands[fd] )) && alias fd='fdfind'

# Docker
alias d='docker'
alias dc='docker compose'

# npm
alias ni='npm install'
alias nr='npm run'
alias nrd='npm run dev'
alias ns='npm start'

# pnpm
alias p='pnpm'
alias pin='pnpm install'
alias prd='pnpm run dev'
alias px='pnpm dlx'

# Bun
alias bi='bun install'
alias br='bun run'
alias brd='bun run dev'
alias bs='bun start'
alias bx='bunx'
alias ba='bun add'
alias bad='bun add --dev'

# uv
alias uvi='uv pip install'
alias uvr='uv pip uninstall'
alias uvs='uv pip sync'
alias uvc='uv pip compile'
alias uvv='uv venv'
