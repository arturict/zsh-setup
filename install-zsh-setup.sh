#!/usr/bin/env bash

set -Eeuo pipefail

SCRIPT_NAME="$(basename "$0")"
POWERLEVEL10K_REPO="https://github.com/romkatv/powerlevel10k.git"
FZF_TAB_REPO="https://github.com/Aloxaf/fzf-tab.git"
ZSH_AUTOSUGGESTIONS_REPO="https://github.com/zsh-users/zsh-autosuggestions.git"
ZSH_SYNTAX_HIGHLIGHTING_REPO="https://github.com/zsh-users/zsh-syntax-highlighting.git"
ZSH_COMPLETIONS_REPO="https://github.com/zsh-users/zsh-completions.git"
PYENV_REPO="https://github.com/pyenv/pyenv.git"
OH_MY_ZSH_REPO="https://github.com/ohmyzsh/ohmyzsh.git"
BUN_INSTALL_URL="https://bun.com/install"
UV_INSTALL_URL="https://astral.sh/uv/install.sh"
NVM_INSTALL_URL="https://raw.githubusercontent.com/nvm-sh/nvm/v0.42.0/install.sh"
SOURCE_DIR="${DEVHUB_SOURCE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"

APT_PACKAGES=(
  bat
  build-essential
  ca-certificates
  command-not-found
  curl
  fzf
  gh
  git
  libbz2-dev
  libffi-dev
  libncursesw5-dev
  liblzma-dev
  libreadline-dev
  libsqlite3-dev
  libssl-dev
  libxml2-dev
  libxmlsec1-dev
  libzstd-dev
  make
  patch
  python3-pip
  python3-venv
  ripgrep
  tk-dev
  tmux
  unzip
  xz-utils
  zlib1g-dev
  zsh
)

# Not packaged on every supported Ubuntu release; the shell works without them.
OPTIONAL_APT_PACKAGES=(
  eza
  fd-find
  zoxide
)

NON_INTERACTIVE=0
FORCE_YES=0
SKIP_SHELL_CHANGE=0
SKIP_OPTIONAL_TOOLS=0
DOCTOR_ONLY=0

EXPECT_PYENV=1
EXPECT_BUN=1
EXPECT_UV=1
EXPECT_AI=1
EXPECT_DEVHUB=1

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  cat <<EOF
Usage: $SCRIPT_NAME [options]

Options:
  --yes, -y             Accept defaults and avoid prompts where possible.
  --non-interactive     Disable prompts entirely.
  --doctor              Verify the current setup without changing anything.
  --skip-shell-change   Do not run chsh.
  --skip-optional-tools Skip pyenv, bun, uv and AI CLIs.
  --help, -h            Show this help text.

Recommended:
  sudo bash $SCRIPT_NAME
EOF
  exit 0
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --yes|-y)
      FORCE_YES=1
      ;;
    --non-interactive)
      NON_INTERACTIVE=1
      FORCE_YES=1
      ;;
    --doctor)
      DOCTOR_ONLY=1
      ;;
    --skip-shell-change)
      SKIP_SHELL_CHANGE=1
      ;;
    --skip-optional-tools)
      SKIP_OPTIONAL_TOOLS=1
      EXPECT_PYENV=0
      EXPECT_BUN=0
      EXPECT_UV=0
      EXPECT_AI=0
      EXPECT_DEVHUB=0
      ;;
    *)
      echo "Unknown option: $1" >&2
      echo "Run '$SCRIPT_NAME --help' for usage." >&2
      exit 1
      ;;
  esac
  shift
done

if [[ ! -t 0 || ! -t 1 ]]; then
  NON_INTERACTIVE=1
fi

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  RED=$'\033[0;31m'
  GREEN=$'\033[0;32m'
  YELLOW=$'\033[1;33m'
  BLUE=$'\033[0;34m'
  BOLD=$'\033[1m'
  NC=$'\033[0m'
else
  RED=""
  GREEN=""
  YELLOW=""
  BLUE=""
  BOLD=""
  NC=""
fi

declare -a SUMMARY_INSTALLED=()
declare -a SUMMARY_UPDATED=()
declare -a SUMMARY_SKIPPED=()
declare -a SUMMARY_WARNINGS=()
declare -a SUMMARY_FAILURES=()

print_header() {
  echo
  echo -e "${BOLD}Artur's Zsh setup installer${NC}"
  echo "========================================"
}

print_step() {
  echo
  echo -e "${BLUE}[$1]${NC} $2"
}

print_success() {
  echo -e "${GREEN}[ok]${NC} $1"
}

print_warning() {
  echo -e "${YELLOW}[warn]${NC} $1"
  SUMMARY_WARNINGS+=("$1")
}

print_error() {
  echo -e "${RED}[err]${NC} $1" >&2
}

on_error() {
  local line_no="$1"
  print_error "Installer stopped at line $line_no."
}

trap 'on_error "$LINENO"' ERR

is_root() {
  [[ "$(id -u)" -eq 0 ]]
}

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    print_error "Required command '$1' is missing."
    exit 1
  fi
}

verify_check() {
  local label="$1"
  local command_string="$2"

  if eval "$command_string"; then
    print_success "$label"
    return 0
  fi

  print_error "$label"
  SUMMARY_FAILURES+=("$label")
  return 1
}

target_user_from_env() {
  if is_root; then
    if [[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]]; then
      printf '%s\n' "$SUDO_USER"
      return
    fi

    if [[ -n "${TARGET_USER:-}" && "${TARGET_USER}" != "root" ]]; then
      printf '%s\n' "$TARGET_USER"
      return
    fi

    print_error "Run the script with sudo from the target account, or set TARGET_USER=<name>."
    exit 1
  fi

  printf '%s\n' "${USER}"
}

require_cmd getent

TARGET_USER="$(target_user_from_env)"
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"

if [[ -z "$TARGET_HOME" || ! -d "$TARGET_HOME" ]]; then
  print_error "Could not determine home directory for user '$TARGET_USER'."
  exit 1
fi

TARGET_ZSH="$TARGET_HOME/.oh-my-zsh"
TARGET_ZSH_CUSTOM="$TARGET_ZSH/custom"
TARGET_CONFIG_DIR="$TARGET_HOME/.config/artur-zsh-setup"
TARGET_CONFIG_FILE="$TARGET_CONFIG_DIR/zshrc.zsh"
TARGET_PROFILE_FILE="$TARGET_CONFIG_DIR/zprofile.zsh"
TARGET_ENV_FILE="$TARGET_CONFIG_DIR/env.zsh"
TARGET_COMPLETIONS_DIR="$TARGET_CONFIG_DIR/completions"
TARGET_ZSHRC="$TARGET_HOME/.zshrc"
TARGET_ZPROFILE="$TARGET_HOME/.zprofile"
TARGET_ZSHENV="$TARGET_HOME/.zshenv"
TARGET_BASHRC="$TARGET_HOME/.bashrc"
TARGET_SHELL="$(getent passwd "$TARGET_USER" | cut -d: -f7)"
ZSH_BIN="${ZSH_BIN:-/usr/bin/zsh}"

run_as_target_user() {
  local command_string="$1"

  if is_root; then
    if command -v sudo >/dev/null 2>&1; then
      sudo -H -u "$TARGET_USER" env HOME="$TARGET_HOME" USER="$TARGET_USER" bash -lc "$command_string"
      return
    fi

    if command -v runuser >/dev/null 2>&1; then
      runuser -u "$TARGET_USER" -- env HOME="$TARGET_HOME" USER="$TARGET_USER" bash -lc "$command_string"
      return
    fi

    print_error "Need either 'sudo' or 'runuser' to switch to $TARGET_USER from root."
    return 1
  else
    env HOME="$TARGET_HOME" USER="$TARGET_USER" bash -lc "$command_string"
  fi
}

run_with_sudo() {
  if is_root; then
    "$@"
  else
    sudo "$@"
  fi
}

record_status() {
  local bucket="$1"
  local label="$2"

  case "$bucket" in
    installed)
      SUMMARY_INSTALLED+=("$label")
      ;;
    updated)
      SUMMARY_UPDATED+=("$label")
      ;;
    skipped)
      SUMMARY_SKIPPED+=("$label")
      ;;
  esac
}

prompt_yes_no() {
  local prompt="$1"
  local default_answer="$2"
  local reply=""

  if [[ "$FORCE_YES" -eq 1 ]]; then
    [[ "$default_answer" == "y" ]] && return 0
    return 1
  fi

  if [[ "$NON_INTERACTIVE" -eq 1 ]]; then
    [[ "$default_answer" == "y" ]] && return 0
    return 1
  fi

  if [[ "$default_answer" == "y" ]]; then
    read -r -p "$prompt [Y/n]: " reply
    [[ -z "$reply" || "$reply" =~ ^[Yy]$ ]]
    return
  fi

  read -r -p "$prompt [y/N]: " reply
  [[ "$reply" =~ ^[Yy]$ ]]
}

ensure_directory() {
  local dir_path="$1"
  run_as_target_user "mkdir -p '$dir_path'"
}

resolve_zsh_bin() {
  if command -v zsh >/dev/null 2>&1; then
    ZSH_BIN="$(command -v zsh)"
  fi

  if [[ ! -x "$ZSH_BIN" ]]; then
    print_error "zsh is not installed at '$ZSH_BIN'."
    exit 1
  fi
}

git_sync_repo() {
  local label="$1"
  local repo_url="$2"
  local destination="$3"

  if run_as_target_user "[[ -d '$destination/.git' ]]"; then
    if run_as_target_user "git -C '$destination' pull --ff-only"; then
      print_success "$label updated"
      record_status updated "$label"
    else
      print_warning "$label exists but could not fast-forward. Left untouched."
      record_status skipped "$label"
    fi
    return
  fi

  if run_as_target_user "[[ -e '$destination' ]]"; then
    print_warning "$label destination exists but is not a git checkout: $destination"
    record_status skipped "$label"
    return
  fi

  ensure_directory "$(dirname "$destination")"
  run_as_target_user "git clone --depth=1 '$repo_url' '$destination'"
  print_success "$label installed"
  record_status installed "$label"
}


install_or_update_bun() {
  local bun_bin="$TARGET_HOME/.bun/bin/bun"
  local existing_bun=""

  existing_bun="$(run_as_target_user "command -v bun 2>/dev/null || true")"

  if run_as_target_user "[[ -x '$bun_bin' ]]"; then
    # The version check runs into GitHub's rate limit at times. That is no reason
    # to stop here and leave the rest of the setup out of date.
    if run_as_target_user "'$bun_bin' upgrade"; then
      print_success "bun updated"
      record_status updated "bun"
    else
      print_warning "bun could not be updated. The installed version stays."
      record_status skipped "bun"
    fi
    return
  fi

  if [[ -n "$existing_bun" && "$existing_bun" != "$bun_bin" ]]; then
    print_warning "bun already exists at $existing_bun. Installing a managed copy in $bun_bin."
  fi

  run_as_target_user "export SHELL='$ZSH_BIN'; curl -fsSL '$BUN_INSTALL_URL' | bash"
  print_success "bun installed"
  record_status installed "bun"
}

install_or_update_uv() {
  local uv_bin="$TARGET_HOME/.local/bin/uv"
  local existing_uv=""

  existing_uv="$(run_as_target_user "command -v uv 2>/dev/null || true")"

  if run_as_target_user "[[ -x '$uv_bin' ]]"; then
    if run_as_target_user "UV_NO_MODIFY_PATH=1 '$uv_bin' self update"; then
      print_success "uv updated"
      record_status updated "uv"
    else
      print_warning "uv could not be updated. The installed version stays."
      record_status skipped "uv"
    fi
    return
  fi

  if [[ -n "$existing_uv" && "$existing_uv" != "$uv_bin" ]]; then
    print_warning "uv already exists at $existing_uv. Installing a managed copy in $uv_bin."
  fi

  run_as_target_user "curl -LsSf '$UV_INSTALL_URL' | env UV_NO_MODIFY_PATH=1 sh"
  print_success "uv installed"
  record_status installed "uv"
}

maybe_optimize_pyenv() {
  if ! run_as_target_user "[[ -x '$TARGET_HOME/.pyenv/src/configure' ]]"; then
    return
  fi

  if run_as_target_user "cd '$TARGET_HOME/.pyenv' && src/configure && make -C src"; then
    print_success "pyenv native extension built"
  else
    print_warning "pyenv native extension build failed. Pyenv still works, just a bit slower."
  fi
}

install_or_update_pyenv() {
  git_sync_repo "pyenv" "$PYENV_REPO" "$TARGET_HOME/.pyenv"
  maybe_optimize_pyenv
}

refresh_completion() {
  local name="$1"
  local command_string="$2"

  # An interactive login shell sees the same PATH as the user.
  run_as_target_user "zsh -lc 'command -v $name' >/dev/null 2>&1" || return 0

  if run_as_target_user "zsh -lc '$command_string' >'$TARGET_COMPLETIONS_DIR/.$name.tmp' 2>/dev/null </dev/null" &&
     run_as_target_user "[[ -s '$TARGET_COMPLETIONS_DIR/.$name.tmp' ]]"; then
    run_as_target_user "mv -f '$TARGET_COMPLETIONS_DIR/.$name.tmp' '$TARGET_COMPLETIONS_DIR/_$name'"
    print_success "$name completion refreshed"
  else
    print_warning "Could not generate the $name completion"
  fi
}

refresh_generated_assets() {
  ensure_directory "$TARGET_COMPLETIONS_DIR"

  # The completions directory is on fpath, so these files are autoloaded on the
  # first <Tab>. Older releases sourced uv.zsh and uvx.zsh on every start.
  run_as_target_user "rm -f '$TARGET_COMPLETIONS_DIR/uv.zsh' '$TARGET_COMPLETIONS_DIR/uvx.zsh'"

  refresh_completion uv "uv generate-shell-completion zsh"
  refresh_completion uvx "uvx --generate-shell-completion zsh"
  refresh_completion gh "gh completion -s zsh"
  refresh_completion docker "docker completion zsh"
  refresh_completion pnpm "pnpm completion zsh"
  refresh_completion codex "codex completion zsh"
}

import_autojump_history() {
  local database="$TARGET_HOME/.local/share/autojump/autojump.txt"

  # zoxide replaced autojump. Take over its directories once, on first contact.
  if command -v zoxide >/dev/null 2>&1 &&
     run_as_target_user "[[ -s '$database' && ! -e '$TARGET_HOME/.local/share/zoxide/db.zo' ]]"; then
    if run_as_target_user "zoxide import --from=autojump '$database'"; then
      print_success "autojump directories imported into zoxide"
    else
      print_warning "Could not import the autojump directories into zoxide"
    fi
  fi
}

compile_shell_files() {
  # zsh reads the compiled copy as long as it is newer than its source.
  if run_as_target_user "zsh -fc '
    for file in \"$TARGET_CONFIG_DIR\"/*.zsh(N) \"$TARGET_HOME/.p10k.zsh\"(N) \\
      \"$TARGET_ZSH_CUSTOM\"/themes/powerlevel10k/{powerlevel10k.zsh-theme,internal/*.zsh,gitstatus/*.zsh}(N) \\
      \"$TARGET_ZSH_CUSTOM\"/plugins/{zsh-syntax-highlighting,zsh-autosuggestions}/*.zsh(N) \\
      \"$TARGET_ZSH/plugins/git/git.plugin.zsh\"(N); do zcompile \$file; done'"; then
    print_success "Shell files compiled"
  else
    print_warning "Could not compile the shell files. The shell works, just starts a bit slower."
  fi
}

install_managed_file() {
  local source_file="$1"
  local destination="$2"

  if is_root; then
    install -o "$TARGET_USER" -g "$TARGET_USER" -m 0644 "$source_file" "$destination"
  else
    install -m 0644 "$source_file" "$destination"
  fi
}

install_managed_shell_files() {
  local file

  ensure_directory "$TARGET_CONFIG_DIR"
  for file in zshenv zprofile env zshrc aliases; do
    install_managed_file "$SOURCE_DIR/shell/$file.zsh" "$TARGET_CONFIG_DIR/$file.zsh"
  done
  print_success "Managed shell files written to $TARGET_CONFIG_DIR"
}




update_loader_file() {
  local shell_file="$1"
  local managed_file="$2"
  local display_name="$3"
  local marker_start="# >>> artur-zsh-setup >>>"
  local marker_end="# <<< artur-zsh-setup <<<"
  local backup_suffix
  backup_suffix="$(date +%Y%m%d_%H%M%S)"
  local existing=""
  local tmp_file
  tmp_file="$(mktemp)"

  if run_as_target_user "[[ -f '$shell_file' ]]"; then
    existing="$(run_as_target_user "cat '$shell_file'")"
    if ! grep -Fq "$marker_start" <<<"$existing"; then
      run_as_target_user "cp '$shell_file' '$shell_file.backup.$backup_suffix'"
      print_success "Backed up existing $display_name to $display_name.backup.$backup_suffix"
    fi
  fi

  cat <<EOF >"$tmp_file"
$marker_start
[[ -f "$managed_file" ]] && source "$managed_file"
$marker_end
EOF

  if [[ -n "$existing" ]]; then
    if grep -Fq "$marker_start" <<<"$existing"; then
      existing="$(perl -0pe 's/\Q'"$marker_start"'\E.*?\Q'"$marker_end"'\E\n?//sm' <<<"$existing")"
    fi
    printf '%s\n\n' "$(cat "$tmp_file")" >"$tmp_file"
    printf '%s' "$existing" >>"$tmp_file"
  fi

  if is_root; then
    install -o "$TARGET_USER" -g "$TARGET_USER" -m 0644 "$tmp_file" "$shell_file"
  else
    install -m 0644 "$tmp_file" "$shell_file"
  fi

  rm -f "$tmp_file"
  print_success "$display_name updated with managed loader block"
}

disable_duplicate_oh_my_zsh() {
  # Earlier releases let the Oh My Zsh installer write its template ~/.zshrc on
  # fresh machines. Below the managed block it loaded Oh My Zsh a second time
  # with a different plugin list, which also rebuilt the completion dump on
  # every start. Only the untouched template is disabled; edited files get a
  # warning so user customisations are never dropped silently.
  local backup_suffix
  local tmp_file
  local result

  run_as_target_user "[[ -f '$TARGET_ZSHRC' ]]" || return 0
  tmp_file="$(mktemp)"
  run_as_target_user "cat '$TARGET_ZSHRC'" >"$tmp_file"

  result="$(perl -0 -e '
    local $/; my $text = <STDIN>;
    $text =~ s/^# >>> artur-zsh-setup >>>.*?^# <<< artur-zsh-setup <<<\n?//msg;
    my @loads = $text =~ /^[ \t]*(?:source|\.)[ \t]+["\x27]?\$\{?ZSH\}?\/oh-my-zsh\.sh/mg;
    exit 0 unless @loads;
    my @themes = $text =~ /^[ \t]*ZSH_THEME=/mg;
    my @plugins = $text =~ /^[ \t]*plugins=/mg;
    # Oh My Zsh settings above the load line (HIST_STAMPS, zstyle, DISABLE_*)
    # only take effect there; any active one makes the file customised.
    my ($before) = $text =~ /\A(.*?)^source \$ZSH\/oh-my-zsh\.sh$/ms;
    my @settings = grep { !/^[ \t]*(?:#|$)/ && !/^(?:export ZSH=.*|ZSH_THEME="robbyrussell"|plugins=\(git\))$/ }
      split /\n/, ($before // "");
    my $stock = @loads == 1 && @themes == 1 && @plugins == 1 && !@settings
      && $text =~ /^ZSH_THEME="robbyrussell"$/m
      && $text =~ /^plugins=\(git\)$/m
      && $text =~ /^source \$ZSH\/oh-my-zsh\.sh$/m;
    print $stock ? "stock" : "custom";
  ' <"$tmp_file")"

  case "$result" in
    stock)
      backup_suffix="$(date +%Y%m%d_%H%M%S)"
      run_as_target_user "cp '$TARGET_ZSHRC' '$TARGET_ZSHRC.backup.$backup_suffix'"
      perl -0pi -e 's/^(ZSH_THEME="robbyrussell"|plugins=\(git\)|source \$ZSH\/oh-my-zsh\.sh)$/# Disabled by artur-zsh-setup: the managed block already loads Oh My Zsh.\n# $1/mg' "$tmp_file"
      if is_root; then
        install -o "$TARGET_USER" -g "$TARGET_USER" -m 0644 "$tmp_file" "$TARGET_ZSHRC"
      else
        install -m 0644 "$tmp_file" "$TARGET_ZSHRC"
      fi
      print_success "Disabled the duplicate Oh My Zsh template in ~/.zshrc (backup: ~/.zshrc.backup.$backup_suffix)"
      ;;
    custom)
      print_warning "~/.zshrc loads Oh My Zsh a second time outside the managed block. Move its customisations into the managed setup and remove that 'source \$ZSH/oh-my-zsh.sh' line for a faster shell."
      ;;
  esac

  rm -f "$tmp_file"
}

disable_duplicate_loaders() {
  # nvm's installer appends lines that load nvm.sh on every start, which takes
  # longer than the rest of the shell together, and earlier releases of this
  # setup appended a tmux loader. The managed files cover both. Only the exact
  # stock lines are touched.
  local backup_suffix
  local tmp_file

  run_as_target_user "[[ -f '$TARGET_ZSHRC' ]]" || return 0
  tmp_file="$(mktemp)"
  run_as_target_user "cat '$TARGET_ZSHRC'" >"$tmp_file"

  perl -pi -e '
    if (/^\[ -s "\$NVM_DIR\/(?:nvm\.sh|bash_completion)" \] && \\\. "\$NVM_DIR\/(?:nvm\.sh|bash_completion)"/) {
      $_ = "# Disabled by artur-zsh-setup, nvm loads on first use: $_";
    } elsif (/^\[\[ -f "\$HOME\/\.config\/artur-zsh-setup\/tmux-auto\.zsh" \]\] && source /) {
      $_ = "";
    }
  ' "$tmp_file"

  if ! run_as_target_user "cat '$TARGET_ZSHRC'" | cmp -s - "$tmp_file"; then
    backup_suffix="$(date +%Y%m%d_%H%M%S)"
    run_as_target_user "cp '$TARGET_ZSHRC' '$TARGET_ZSHRC.backup.loaders.$backup_suffix'"
    install_managed_file "$tmp_file" "$TARGET_ZSHRC"
    print_success "Disabled duplicate nvm and tmux loaders in ~/.zshrc (backup: ~/.zshrc.backup.loaders.$backup_suffix)"
  fi

  rm -f "$tmp_file"
}

ensure_fzf_shell_files() {
  # Ubuntu ships the key bindings of fzf as documentation, which minimized
  # servers and containers leave out. fzf only prints them itself since 0.48.
  local examples="/usr/share/doc/fzf/examples"
  if [[ -r "$examples/key-bindings.zsh" ]] || fzf --zsh >/dev/null 2>&1; then
    return
  fi
  run_with_sudo apt-get install -y --reinstall \
    -o "Dpkg::Options::=--path-include=$examples/*" fzf ||
    print_warning "The key bindings of fzf could not be installed"
}

install_apt_packages() {
  print_step "1" "Installing Ubuntu packages with apt"
  export DEBIAN_FRONTEND=noninteractive
  run_with_sudo apt-get update
  run_with_sudo apt-get install -y "${APT_PACKAGES[@]}"

  local package
  local -a optional=()
  for package in "${OPTIONAL_APT_PACKAGES[@]}"; do
    if [[ -n "$(apt-cache madison "$package")" ]]; then
      optional+=("$package")
    else
      print_warning "$package is not packaged for this Ubuntu release"
    fi
  done
  if [[ "${#optional[@]}" -gt 0 ]]; then
    run_with_sudo apt-get install -y "${optional[@]}"
  fi

  ensure_fzf_shell_files
  resolve_zsh_bin

  if command -v update-command-not-found >/dev/null 2>&1; then
    run_with_sudo update-command-not-found || print_warning "command-not-found database refresh failed"
  fi

  print_success "System packages installed"
}

configure_default_shell() {
  if [[ "$SKIP_SHELL_CHANGE" -eq 1 ]]; then
    print_warning "Skipping shell change by request"
    record_status skipped "default shell change"
    return
  fi

  if [[ "$TARGET_SHELL" == "$ZSH_BIN" ]]; then
    print_success "Default shell for $TARGET_USER is already zsh"
    record_status skipped "default shell change"
    return
  fi

  if ! prompt_yes_no "Change login shell for $TARGET_USER to $ZSH_BIN?" "y"; then
    print_warning "Default shell left unchanged"
    record_status skipped "default shell change"
    return
  fi

  if is_root; then
    chsh -s "$ZSH_BIN" "$TARGET_USER"
  else
    chsh -s "$ZSH_BIN"
  fi

  print_success "Default shell changed to zsh for $TARGET_USER"
  record_status installed "default shell change"
}

install_zsh_stack() {
  print_step "2" "Installing or updating Oh My Zsh, theme and plugins"
  # Cloned instead of installed: the managed config sources single files from it,
  # and its installer would write a second, competing ~/.zshrc.
  git_sync_repo "Oh My Zsh" "$OH_MY_ZSH_REPO" "$TARGET_ZSH"
  git_sync_repo "Powerlevel10k" "$POWERLEVEL10K_REPO" "$TARGET_ZSH_CUSTOM/themes/powerlevel10k"
  git_sync_repo "fzf-tab" "$FZF_TAB_REPO" "$TARGET_ZSH_CUSTOM/plugins/fzf-tab"
  git_sync_repo "zsh-autosuggestions" "$ZSH_AUTOSUGGESTIONS_REPO" "$TARGET_ZSH_CUSTOM/plugins/zsh-autosuggestions"
  git_sync_repo "zsh-syntax-highlighting" "$ZSH_SYNTAX_HIGHLIGHTING_REPO" "$TARGET_ZSH_CUSTOM/plugins/zsh-syntax-highlighting"
  git_sync_repo "zsh-completions" "$ZSH_COMPLETIONS_REPO" "$TARGET_ZSH_CUSTOM/plugins/zsh-completions"
}

install_optional_tools() {
  if [[ "$SKIP_OPTIONAL_TOOLS" -eq 1 ]]; then
    print_warning "Skipping optional user tools by request"
    record_status skipped "pyenv"
    record_status skipped "bun"
    record_status skipped "uv"
    return
  fi

  print_step "3" "Installing or updating user-level tools"

  if prompt_yes_no "Install or update pyenv for $TARGET_USER?" "y"; then
    install_or_update_pyenv
  else
    EXPECT_PYENV=0
    record_status skipped "pyenv"
  fi

  if prompt_yes_no "Install or update Bun for $TARGET_USER? (required for the OpenTUI dashboard)" "y"; then
    install_or_update_bun
  else
    EXPECT_BUN=0
    EXPECT_DEVHUB=0
    record_status skipped "bun"
  fi

  if prompt_yes_no "Install or update uv for $TARGET_USER?" "y"; then
    install_or_update_uv
  else
    EXPECT_UV=0
    record_status skipped "uv"
  fi
}

install_ai_clis() {
  print_step "4" "Installing development and AI CLIs"

  if [[ "$SKIP_OPTIONAL_TOOLS" -eq 1 ]]; then
    print_warning "Skipping AI CLIs because optional tools were disabled"
    record_status skipped "Codex, Claude Code and OpenCode"
    return
  fi

  if ! prompt_yes_no "Install or update Codex, Claude Code and OpenCode for $TARGET_USER?" "y"; then
    EXPECT_AI=0
    record_status skipped "Codex, Claude Code and OpenCode"
    return
  fi

  if ! run_as_target_user "[[ -s '$TARGET_HOME/.nvm/nvm.sh' ]]"; then
    run_as_target_user "PROFILE=/dev/null curl -fsSL '$NVM_INSTALL_URL' | PROFILE=/dev/null bash"
    record_status installed "nvm"
  else
    record_status skipped "nvm already installed"
  fi

  run_as_target_user "export NVM_DIR='$TARGET_HOME/.nvm'; . '$TARGET_HOME/.nvm/nvm.sh'; nvm install --lts; nvm alias default 'lts/*'; npm install -g @openai/codex @anthropic-ai/claude-code"
  run_as_target_user "'$TARGET_HOME/.bun/bin/bun' add -g opencode-ai"
  print_success "Codex, Claude Code and OpenCode installed or updated"
}

install_devhub_assets() {
  print_step "5" "Installing devhub, tmux and learning content"
  local bin_dir="$TARGET_HOME/.local/bin"
  local content_dir="$TARGET_CONFIG_DIR/content"
  local app_dir="$TARGET_HOME/.local/share/devhub"

  if [[ "$EXPECT_DEVHUB" -eq 0 ]]; then
    print_warning "Skipping devhub because Bun was not selected"
    record_status skipped "devhub OpenTUI"
    return
  fi

  ensure_directory "$bin_dir"
  ensure_directory "$content_dir"
  ensure_directory "$app_dir"
  ensure_directory "$TARGET_HOME/repos"
  ensure_directory "$TARGET_HOME/school"
  ensure_directory "$TARGET_HOME/scratch"

  if is_root; then
    install -o "$TARGET_USER" -g "$TARGET_USER" -m 0755 "$SOURCE_DIR/bin/devhub" "$bin_dir/devhub"
    install -o "$TARGET_USER" -g "$TARGET_USER" -m 0755 "$SOURCE_DIR/bin/devhub-core" "$bin_dir/devhub-core"
    install -o "$TARGET_USER" -g "$TARGET_USER" -m 0755 "$SOURCE_DIR/bin/t" "$bin_dir/t"
    install -o "$TARGET_USER" -g "$TARGET_USER" -m 0644 "$SOURCE_DIR/assets/tmux.conf" "$TARGET_HOME/.tmux.conf"
    install -o "$TARGET_USER" -g "$TARGET_USER" -m 0644 "$SOURCE_DIR/assets/tmux-auto.zsh" "$TARGET_CONFIG_DIR/tmux-auto.zsh"
    install -o "$TARGET_USER" -g "$TARGET_USER" -m 0644 "$SOURCE_DIR/assets/tmux-auto.bash" "$TARGET_CONFIG_DIR/tmux-auto.bash"
    install -o "$TARGET_USER" -g "$TARGET_USER" -m 0644 "$SOURCE_DIR/content/tips.tsv" "$content_dir/tips.tsv"
    install -o "$TARGET_USER" -g "$TARGET_USER" -m 0644 "$SOURCE_DIR/content/lessons.tsv" "$content_dir/lessons.tsv"
    install -o "$TARGET_USER" -g "$TARGET_USER" -m 0644 "$SOURCE_DIR/tui/package.json" "$SOURCE_DIR/tui/bun.lock" "$SOURCE_DIR/tui/index.ts" "$app_dir/"
    chown -R "$TARGET_USER:$TARGET_USER" "$app_dir"
  else
    install -m 0755 "$SOURCE_DIR/bin/devhub" "$bin_dir/devhub"
    install -m 0755 "$SOURCE_DIR/bin/devhub-core" "$bin_dir/devhub-core"
    install -m 0755 "$SOURCE_DIR/bin/t" "$bin_dir/t"
    install -m 0644 "$SOURCE_DIR/assets/tmux.conf" "$TARGET_HOME/.tmux.conf"
    install -m 0644 "$SOURCE_DIR/assets/tmux-auto.zsh" "$TARGET_CONFIG_DIR/tmux-auto.zsh"
    install -m 0644 "$SOURCE_DIR/assets/tmux-auto.bash" "$TARGET_CONFIG_DIR/tmux-auto.bash"
    install -m 0644 "$SOURCE_DIR/content/tips.tsv" "$content_dir/tips.tsv"
    install -m 0644 "$SOURCE_DIR/content/lessons.tsv" "$content_dir/lessons.tsv"
    install -m 0644 "$SOURCE_DIR/tui/package.json" "$SOURCE_DIR/tui/bun.lock" "$SOURCE_DIR/tui/index.ts" "$app_dir/"
  fi

  run_as_target_user "cd '$app_dir' && '$TARGET_HOME/.bun/bin/bun' install --production --frozen-lockfile"

  if run_as_target_user "[[ -f '$TARGET_BASHRC' ]]" && ! run_as_target_user "grep -Fq 'artur-zsh-setup/tmux-auto.bash' '$TARGET_BASHRC'"; then
    run_as_target_user "printf '\n[[ -f \"\$HOME/.config/artur-zsh-setup/tmux-auto.bash\" ]] && source \"\$HOME/.config/artur-zsh-setup/tmux-auto.bash\"\n' >> '$TARGET_BASHRC'"
  fi
  run_as_target_user "tmux -L devhub-config-test -f '$TARGET_HOME/.tmux.conf' new-session -d -s test && tmux -L devhub-config-test kill-server"
  print_success "devhub and tmux workflow installed"
}

apply_shell_config() {
  print_step "6" "Writing shell configuration"
  install_managed_shell_files
  update_loader_file "$TARGET_ZSHRC" '$HOME/.config/artur-zsh-setup/zshrc.zsh' '~/.zshrc'
  update_loader_file "$TARGET_ZPROFILE" '$HOME/.config/artur-zsh-setup/zprofile.zsh' '~/.zprofile'
  update_loader_file "$TARGET_ZSHENV" '$HOME/.config/artur-zsh-setup/zshenv.zsh' '~/.zshenv'
  disable_duplicate_oh_my_zsh
  disable_duplicate_loaders
  import_autojump_history
  refresh_generated_assets
  compile_shell_files
}

zshrc_loads_oh_my_zsh_directly() {
  run_as_target_user "cat '$TARGET_ZSHRC' 2>/dev/null" | grep -Eq '^[[:space:]]*(source|\.)[[:space:]]+.?\$\{?ZSH\}?/oh-my-zsh\.sh'
}

verify_installation() {
  print_step "7" "Verifying installation"

  verify_check "zsh is installed" "command -v zsh >/dev/null 2>&1" || true
  verify_check "git is installed" "command -v git >/dev/null 2>&1" || true
  verify_check "curl is installed" "command -v curl >/dev/null 2>&1" || true
  verify_check "fzf is installed" "command -v fzf >/dev/null 2>&1" || true
  verify_check "gh is installed" "command -v gh >/dev/null 2>&1" || true
  verify_check "ripgrep is installed" "command -v rg >/dev/null 2>&1" || true
  verify_check "tmux is installed" "command -v tmux >/dev/null 2>&1" || true
  if [[ "$EXPECT_DEVHUB" -eq 1 ]]; then
    verify_check "devhub is installed" "run_as_target_user \"[[ -x '$TARGET_HOME/.local/bin/devhub' ]]\"" || true
    verify_check "devhub starts" "run_as_target_user \"'$TARGET_HOME/.local/bin/devhub' --version >/dev/null\"" || true
  fi
  if [[ "$EXPECT_AI" -eq 1 ]]; then
    verify_check "Codex is available" "run_as_target_user \"zsh -l -c 'command -v codex >/dev/null'\"" || true
    verify_check "Claude Code is available" "run_as_target_user \"zsh -l -c 'command -v claude >/dev/null'\"" || true
    verify_check "OpenCode is available" "run_as_target_user \"zsh -l -c 'command -v opencode >/dev/null'\"" || true
    verify_check "Node.js is on PATH without loading nvm" "run_as_target_user \"zsh -i -c 'command -v node >/dev/null && (( ! \\\$+functions[nvm_ls_current] ))'\"" || true
    verify_check "nvm loads on first use" "run_as_target_user \"zsh -i -c 'nvm --version >/dev/null'\"" || true
  fi
  verify_check "bat or batcat is installed" "command -v bat >/dev/null 2>&1 || command -v batcat >/dev/null 2>&1" || true
  verify_check "Oh My Zsh exists" "run_as_target_user \"[[ -d '$TARGET_ZSH' ]]\"" || true
  verify_check "Powerlevel10k exists" "run_as_target_user \"[[ -d '$TARGET_ZSH_CUSTOM/themes/powerlevel10k' ]]\"" || true
  verify_check "fzf-tab exists" "run_as_target_user \"[[ -d '$TARGET_ZSH_CUSTOM/plugins/fzf-tab' ]]\"" || true
  verify_check "zsh-autosuggestions exists" "run_as_target_user \"[[ -d '$TARGET_ZSH_CUSTOM/plugins/zsh-autosuggestions' ]]\"" || true
  verify_check "zsh-syntax-highlighting exists" "run_as_target_user \"[[ -d '$TARGET_ZSH_CUSTOM/plugins/zsh-syntax-highlighting' ]]\"" || true
  verify_check "zsh-completions exists" "run_as_target_user \"[[ -d '$TARGET_ZSH_CUSTOM/plugins/zsh-completions' ]]\"" || true
  verify_check "Managed config exists" "run_as_target_user \"[[ -f '$TARGET_CONFIG_FILE' ]]\"" || true
  verify_check "Managed login profile exists" "run_as_target_user \"[[ -f '$TARGET_PROFILE_FILE' ]]\"" || true
  verify_check "Managed PATH setup exists" "run_as_target_user \"[[ -f '$TARGET_ENV_FILE' ]]\"" || true
  verify_check "Managed config syntax is valid" "run_as_target_user \"for file in '$TARGET_CONFIG_DIR'/*.zsh; do zsh -n \\\"\\\$file\\\" || exit 1; done\"" || true
  verify_check "~/.zshrc loads Oh My Zsh only through the managed block" "! zshrc_loads_oh_my_zsh_directly" || true
  verify_check "Login zsh startup succeeds" "run_as_target_user \"zsh -l -c 'exit 0'\"" || true
  verify_check "Interactive zsh startup succeeds" "run_as_target_user \"zsh -i -c 'exit 0'\"" || true
  verify_check "git is available inside zsh" "run_as_target_user \"zsh -i -c 'command -v git >/dev/null 2>&1'\"" || true
  verify_check "fzf is available inside zsh" "run_as_target_user \"zsh -i -c 'command -v fzf >/dev/null 2>&1'\"" || true
  verify_check "gh is available inside zsh" "run_as_target_user \"zsh -i -c 'command -v gh >/dev/null 2>&1'\"" || true

  if [[ "$EXPECT_PYENV" -eq 1 ]]; then
    verify_check "pyenv exists" "run_as_target_user \"[[ -x '$TARGET_HOME/.pyenv/bin/pyenv' ]]\"" || true
    verify_check "pyenv is available in login zsh" "run_as_target_user \"zsh -l -c 'command -v pyenv >/dev/null 2>&1 && pyenv --version >/dev/null 2>&1'\"" || true
    verify_check "pyenv is available inside zsh" "run_as_target_user \"zsh -i -c 'command -v pyenv >/dev/null 2>&1 && pyenv --version >/dev/null 2>&1'\"" || true
  fi

  if [[ "$EXPECT_BUN" -eq 1 ]]; then
    verify_check "bun exists" "run_as_target_user \"[[ -x '$TARGET_HOME/.bun/bin/bun' ]]\"" || true
    verify_check "bun is available in login zsh" "run_as_target_user \"zsh -l -c 'command -v bun >/dev/null 2>&1 && bun --version >/dev/null 2>&1'\"" || true
    verify_check "bun is available inside zsh" "run_as_target_user \"zsh -i -c 'command -v bun >/dev/null 2>&1 && bun --version >/dev/null 2>&1'\"" || true
  fi

  if [[ "$EXPECT_UV" -eq 1 ]]; then
    verify_check "uv exists" "run_as_target_user \"[[ -x '$TARGET_HOME/.local/bin/uv' ]]\"" || true
    verify_check "uvx exists" "run_as_target_user \"[[ -x '$TARGET_HOME/.local/bin/uvx' ]]\"" || true
    verify_check "uv completion exists" "run_as_target_user \"[[ -f '$TARGET_COMPLETIONS_DIR/_uv' ]]\"" || true
    verify_check "uv is available in login zsh" "run_as_target_user \"zsh -l -c 'command -v uv >/dev/null 2>&1 && uv --version >/dev/null 2>&1'\"" || true
    verify_check "uv is available inside zsh" "run_as_target_user \"zsh -i -c 'command -v uv >/dev/null 2>&1 && uv --version >/dev/null 2>&1'\"" || true
  fi

  if [[ "${#SUMMARY_FAILURES[@]}" -gt 0 ]]; then
    return 1
  fi
}

maybe_run_p10k_configure() {
  print_step "8" "Finishing"

  if ! prompt_yes_no "Launch 'p10k configure' now for $TARGET_USER?" "n"; then
    print_success "Skipped Powerlevel10k configuration"
    return
  fi

  if [[ "$NON_INTERACTIVE" -eq 1 ]]; then
    print_warning "Cannot launch p10k configure in non-interactive mode"
    return
  fi

  run_as_target_user "zsh -lic 'p10k configure'"
}

print_summary() {
  local item

  echo
  echo -e "${BOLD}Summary${NC}"
  echo "========================================"

  if [[ "${#SUMMARY_INSTALLED[@]}" -gt 0 ]]; then
    echo "Installed:"
    for item in "${SUMMARY_INSTALLED[@]}"; do
      echo "  - $item"
    done
  fi

  if [[ "${#SUMMARY_UPDATED[@]}" -gt 0 ]]; then
    echo "Updated:"
    for item in "${SUMMARY_UPDATED[@]}"; do
      echo "  - $item"
    done
  fi

  if [[ "${#SUMMARY_SKIPPED[@]}" -gt 0 ]]; then
    echo "Skipped:"
    for item in "${SUMMARY_SKIPPED[@]}"; do
      echo "  - $item"
    done
  fi

  if [[ "${#SUMMARY_WARNINGS[@]}" -gt 0 ]]; then
    echo "Warnings:"
    for item in "${SUMMARY_WARNINGS[@]}"; do
      echo "  - $item"
    done
  fi

  if [[ "${#SUMMARY_FAILURES[@]}" -gt 0 ]]; then
    echo "Failed checks:"
    for item in "${SUMMARY_FAILURES[@]}"; do
      echo "  - $item"
    done
  fi

  echo
  echo "Target user : $TARGET_USER"
  echo "Target home : $TARGET_HOME"
  echo "Managed rc  : $TARGET_CONFIG_FILE"
  echo "Managed login: $TARGET_PROFILE_FILE"
  echo
  if [[ "${#SUMMARY_FAILURES[@]}" -eq 0 ]]; then
    echo "Next steps:"
    echo "  1. Open a new terminal, or run: exec zsh"
    echo "  2. If you skipped the prompt setup, run: p10k configure"
    echo "  3. Re-run health checks anytime with: bash $SCRIPT_NAME --doctor"
  else
    echo "The setup is not healthy yet. Fix the failed checks above, then re-run: bash $SCRIPT_NAME --doctor"
  fi
}

print_header
echo "Running as  : $(id -un)"
echo "Target user : $TARGET_USER"
echo "Target home : $TARGET_HOME"

if [[ "$DOCTOR_ONLY" -eq 1 ]]; then
  if command -v zsh >/dev/null 2>&1; then
    resolve_zsh_bin
  fi
  verify_installation || true
  print_summary
  if [[ "${#SUMMARY_FAILURES[@]}" -eq 0 ]]; then
    exit 0
  fi

  exit 1
fi

install_apt_packages
configure_default_shell
install_zsh_stack
install_optional_tools
install_ai_clis
apply_shell_config
install_devhub_assets
verify_installation || true
maybe_run_p10k_configure
print_summary

if [[ "${#SUMMARY_FAILURES[@]}" -eq 0 ]]; then
  exit 0
fi

exit 1
