# shellcheck shell=bash
# Variables here are used by lib/phases.sh, bin/setup, and the package scripts.
# shellcheck disable=SC2034
# Shared helpers: logging, prompts, host detection, machine state.

STATE_DIR="$HOME/.config/setup"
MACHINE_ENV="$STATE_DIR/machine.env"
IDENTITY_FILE="$STATE_DIR/identity.gitconfig"
LOG_DIR="$HOME/.local/state/setup/logs"
APPLIED_FILE="$HOME/.local/state/setup/last-applied-tree"
NIX_INSTALLER_VERSION="v3.24.5"

export NIX_CONFIG="experimental-features = nix-command flakes"

if [ -t 1 ]; then
  _bold=$'\e[1m' _red=$'\e[31m' _yellow=$'\e[33m' _blue=$'\e[34m' _reset=$'\e[0m'
else
  _bold='' _red='' _yellow='' _blue='' _reset=''
fi

step() { printf '\n%s[*] %s%s\n' "$_bold$_blue" "$*" "$_reset"; }
info() { printf '    %s\n' "$*"; }
warn() { printf '%swarning:%s %s\n' "$_yellow" "$_reset" "$*" >&2; }
die()  { printf '%serror:%s %s\n' "$_red" "$_reset" "$*" >&2; exit 1; }

# Items for the end-of-run summary. A file, because phases run in subshells.
RUN_NOTES="$(mktemp -t setup-notes.XXXXXX)"
trap 'rm -f "$RUN_NOTES"' EXIT
note() { printf '%s\n' "$*" >>"$RUN_NOTES"; }

YES=0
interactive() { [ "$YES" = 0 ] && [ -t 0 ]; }

# ask "Question" default -> answer on stdout
ask() {
  local reply
  if interactive; then
    read -r -p "    $1 [$2]: " reply
    printf '%s' "${reply:-$2}"
  else
    printf '%s' "$2"
  fi
}

confirm() {
  local reply
  interactive || return 0
  read -r -p "    $1 [Y/n]: " reply
  case "$reply" in [nN]*) return 1 ;; *) return 0 ;; esac
}

start_log() {
  mkdir -p "$LOG_DIR"
  LOG_FILE="$LOG_DIR/$(date +%Y%m%d-%H%M%S)-$1.log"
  exec > >(tee -a "$LOG_FILE") 2>&1
}

# --- Host detection ----------------------------------------------------------

detect_host() {
  # shellcheck disable=SC1091
  . /etc/os-release
  case " ${ID:-} ${ID_LIKE:-} " in
    *" fedora "*) PKG=dnf ;;
    *" debian "* | *" ubuntu "*) PKG=apt ;;
    *) die "unsupported distro: ${PRETTY_NAME:-unknown} (need Debian, Ubuntu, or Fedora)" ;;
  esac
  DISTRO_ID="$ID"
  DISTRO_CODENAME="${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}"

  ARCH="$(uname -m)"
  case "$ARCH" in
    x86_64) DEB_ARCH=amd64 ;;
    aarch64) DEB_ARCH=arm64 ;;
    *) die "unsupported architecture: $ARCH" ;;
  esac

  WSL=0
  grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null && WSL=1

  SYSTEMD=0
  [ -d /run/systemd/system ] && SYSTEMD=1

  if [ -n "${SETUP_GUI:-}" ]; then
    GUI="$SETUP_GUI"
  elif [ "$WSL" = 1 ]; then
    GUI=0
  elif [ -n "${XDG_CURRENT_DESKTOP:-}" ]; then
    GUI=1
  elif [ "$SYSTEMD" = 1 ] && [ "$(systemctl get-default 2>/dev/null)" = graphical.target ]; then
    GUI=1
  else
    GUI=0
  fi

  if [ "$(id -u)" = 0 ]; then
    SUDO=()
  elif command -v sudo >/dev/null; then
    SUDO=(sudo)
  else
    SUDO=(false)
  fi

  USER="${USER:-$(id -un)}"
  export USER
}

print_host() {
  info "host: $(hostname 2>/dev/null || cat /etc/hostname) ($DISTRO_ID, $ARCH, pkg=$PKG, gui=$GUI, wsl=$WSL, systemd=$SYSTEMD)"
  info "profile: $PROFILE    repo: $SETUP_DIR"
}

# --- Machine state -----------------------------------------------------------

load_profile() {
  PROFILE="${PROFILE:-}"
  if [ -z "$PROFILE" ] && [ -f "$MACHINE_ENV" ]; then
    PROFILE="$(sed -n 's/^PROFILE=//p' "$MACHINE_ENV")"
  fi
  [ -n "$PROFILE" ] || die "no profile set for this machine; run: setup install --profile <work|full>"
  case "$PROFILE" in work | full) ;; *) die "unknown profile: $PROFILE" ;; esac
}

save_profile() {
  mkdir -p "$STATE_DIR"
  printf 'PROFILE=%s\n' "$PROFILE" >"$MACHINE_ENV"
}

# Profiles are cumulative: full = work + full.
profile_chain() {
  case "$PROFILE" in
    work) echo work ;;
    full) echo work full ;;
  esac
}

# Hash of the working tree (tracked + untracked, respecting .gitignore),
# without touching the real index. Used to tie `promote` to a successful apply.
worktree_hash() {
  local idx
  idx="$(mktemp)"
  rm -f "$idx"
  GIT_INDEX_FILE="$idx" git -C "$SETUP_DIR" add -A >/dev/null 2>&1
  GIT_INDEX_FILE="$idx" git -C "$SETUP_DIR" write-tree
  rm -f "$idx"
}

git_s() { git -C "$SETUP_DIR" "$@"; }
