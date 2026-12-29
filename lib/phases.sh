# shellcheck shell=bash
# Install phases. Each is idempotent: it checks state before acting.

# --- CLI ---------------------------------------------------------------------

link_cli() {
  local bin="$HOME/.local/bin/setup"
  [ "$(readlink "$bin" 2>/dev/null)" = "$SETUP_DIR/bin/setup" ] && return 0
  mkdir -p "$(dirname "$bin")"
  ln -sfn "$SETUP_DIR/bin/setup" "$bin"
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) note "Open a new shell to put 'setup' on your PATH (or run $bin)." ;;
  esac
}

# --- System packages ---------------------------------------------------------

read_list() { sed -e 's/#.*//' -e 's/[[:space:]]*$//' -e '/^$/d' "$1"; }

pkg_installed() {
  case "$PKG" in
    apt) dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'ok installed' ;;
    dnf) rpm -q --whatprovides "$1" >/dev/null 2>&1 ;;
  esac
}

pkg_install() {
  local p missing=()
  for p in "$@"; do pkg_installed "$p" || missing+=("$p"); done
  [ "${#missing[@]}" -eq 0 ] && return 0
  info "installing: ${missing[*]}"
  case "$PKG" in
    apt)
      "${SUDO[@]}" apt-get update -qq
      "${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${missing[@]}"
      ;;
    dnf) "${SUDO[@]}" dnf install -y -q "${missing[@]}" ;;
  esac
}

# Loads a third-party repo script (packages/repos/<profile>/<name>.sh) and
# prints its package names for this distro family. Run in a subshell.
repo_packages() {
  local apt_packages=() dnf_packages=() gui_only=0
  # shellcheck disable=SC1090
  source "$1"
  [ "$gui_only" = 1 ] && [ "$GUI" = 0 ] && return 0
  if [ "$PKG" = apt ]; then printf '%s\n' "${apt_packages[@]}"; else printf '%s\n' "${dnf_packages[@]}"; fi
}

run_repo_script() {
  local apt_packages=() dnf_packages=() gui_only=0 pkgs=()
  # shellcheck disable=SC1090
  source "$1"
  [ "$gui_only" = 1 ] && [ "$GUI" = 0 ] && return 0
  if [ "$PKG" = apt ]; then pkgs=("${apt_packages[@]}"); else pkgs=("${dnf_packages[@]}"); fi
  info "repo: $(basename "$1" .sh)"
  "repo_$PKG"
  pkg_install "${pkgs[@]}"
  if declare -F post_install >/dev/null; then post_install; fi
}

run_curl_script() {
  local gui_only=0
  # shellcheck disable=SC1090
  source "$1"
  [ "$gui_only" = 1 ] && [ "$GUI" = 0 ] && return 0
  if is_installed; then return 0; fi
  info "curl installer: $(basename "$1" .sh)"
  do_install
}

# All system packages the repo manages for the given profiles.
managed_packages() {
  local p f
  for p in "$@"; do
    f="$SETUP_DIR/packages/$PKG/$p.txt"
    [ -f "$f" ] && read_list "$f"
    for f in "$SETUP_DIR/packages/repos/$p"/*.sh; do
      [ -e "$f" ] && (repo_packages "$f")
    done
  done
  [ "$GUI" = 1 ] && echo flatpak
  return 0
}

set_login_shell() {
  local zsh_path current
  for zsh_path in /usr/bin/zsh /bin/zsh; do [ -x "$zsh_path" ] && break; done
  [ -x "$zsh_path" ] || { warn "zsh not found; login shell unchanged"; return 0; }
  current="$(getent passwd "$USER" | cut -d: -f7)"
  [ "$(readlink -f "$current")" = "$(readlink -f "$zsh_path")" ] && return 0
  info "changing login shell to $zsh_path"
  "${SUDO[@]}" usermod -s "$zsh_path" "$USER"
  note "Log out and back in to start using zsh."
}

phase_system() {
  [ "${SUDO[0]:-}" = false ] && die "the system phase needs root or sudo"
  local p f pkgs=()
  for p in $(profile_chain); do
    f="$SETUP_DIR/packages/$PKG/$p.txt"
    [ -f "$f" ] && mapfile -t -O "${#pkgs[@]}" pkgs < <(read_list "$f")
  done
  [ "$GUI" = 1 ] && pkgs+=(flatpak)
  pkg_install "${pkgs[@]}"

  for p in $(profile_chain); do
    for f in "$SETUP_DIR/packages/repos/$p"/*.sh; do
      [ -e "$f" ] && (run_repo_script "$f")
    done
  done
  for p in $(profile_chain); do
    for f in "$SETUP_DIR/packages/curl/$p"/*.sh; do
      [ -e "$f" ] && (run_curl_script "$f")
    done
  done

  set_login_shell
  info "system packages up to date"
}

upgrade_system() {
  local pkgs=()
  # shellcheck disable=SC2046
  mapfile -t pkgs < <(managed_packages $(profile_chain))
  [ "${#pkgs[@]}" -eq 0 ] && return 0
  info "upgrading: ${pkgs[*]}"
  case "$PKG" in
    apt)
      "${SUDO[@]}" apt-get update -qq
      "${SUDO[@]}" env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --only-upgrade "${pkgs[@]}"
      ;;
    dnf) "${SUDO[@]}" dnf upgrade -y -q "${pkgs[@]}" ;;
  esac
}

# --- Nix ---------------------------------------------------------------------

nix_available() {
  command -v nix >/dev/null && return 0
  local f=/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
  if [ -e "$f" ]; then
    set +u
    # shellcheck disable=SC1090
    . "$f"
    set -u
  fi
  command -v nix >/dev/null
}

phase_nix() {
  if nix_available; then
    info "already installed: $(nix --version)"
    return 0
  fi
  if [ "$WSL" = 1 ] && [ "$SYSTEMD" = 0 ]; then
    die "WSL needs systemd: add '[boot] systemd=true' to /etc/wsl.conf, run 'wsl --shutdown' from Windows, then re-run"
  fi
  local args=(install --no-confirm)
  [ "$SYSTEMD" = 0 ] && args=(install linux --init none --no-confirm)
  info "installing Nix (Determinate installer $NIX_INSTALLER_VERSION)"
  curl --proto '=https' --tlsv1.2 -sSfL "https://install.determinate.systems/nix/tag/$NIX_INSTALLER_VERSION" |
    sh -s -- "${args[@]}"
  nix_available || die "Nix installed but not found on PATH"
}

# --- Home Manager ------------------------------------------------------------

warn_untracked() {
  git_s rev-parse --git-dir >/dev/null 2>&1 || return 0
  local untracked
  untracked="$(git_s ls-files --others --exclude-standard)"
  [ -z "$untracked" ] && return 0
  warn "Nix ignores files git doesn't track yet. Run 'git add' on any of these that the config uses:"
  printf '%s\n' "$untracked" | sed 's/^/      /'
}

phase_home() {
  nix_available || die "Nix is not installed"
  warn_untracked
  local tree
  tree="$(worktree_hash 2>/dev/null || true)"
  export SETUP_USER="$USER" SETUP_HOME="$HOME" SETUP_DIR SETUP_GUI="$GUI" SETUP_WSL="$WSL" \
    SETUP_SYSTEM="$ARCH-linux"
  nix run "$SETUP_DIR#home-manager" -- switch --impure --flake "$SETUP_DIR#$PROFILE" \
    -b "bak.$(date +%Y%m%d%H%M%S)"
  mkdir -p "$(dirname "$APPLIED_FILE")"
  printf '%s\n' "$tree" >"$APPLIED_FILE"
}

# Home Manager's genericLinux target ships a root script that links the
# drivers Nix GUI apps need to /run/opengl-driver. Rerun it when it changes.
gpu_setup() {
  local script pkg
  [ "$SYSTEMD" = 1 ] || return 0 # needs systemd-tmpfiles; skips CI containers
  script="$(readlink -f "$HOME/.nix-profile/bin/non-nixos-gpu-setup" 2>/dev/null)" || return 0
  [ -x "$script" ] || return 0
  pkg="$(dirname "$(dirname "$script")")"
  if [ -e /run/opengl-driver ] &&
    [ "$(readlink -f /etc/tmpfiles.d/non-nixos-gpu.conf)" = "$pkg/lib/tmpfiles.d/non-nixos-gpu.conf" ]; then
    return 0
  fi
  [ "${SUDO[0]:-}" = false ] && die "GPU driver setup needs root or sudo"
  info "linking GPU drivers for Nix apps"
  "${SUDO[@]}" "$script"
}

# Ubuntu restricts unprivileged user namespaces to binaries with an AppArmor
# profile allowing them; Nix's bwrap (used by buildFHSEnv apps) has none.
phase_apparmor() {
  local src="$SETUP_DIR/config/apparmor/nix-bwrap" dst=/etc/apparmor.d/nix-bwrap
  [ "$(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns 2>/dev/null)" = 1 ] || return 0
  command -v apparmor_parser >/dev/null || return 0
  cmp -s "$src" "$dst" && return 0
  [ "${SUDO[0]:-}" = false ] && die "AppArmor profile setup needs root or sudo"
  info "installing AppArmor profile for Nix bubblewrap"
  "${SUDO[@]}" install -m 644 "$src" "$dst"
  "${SUDO[@]}" apparmor_parser -r "$dst"
}

# --- Identity ----------------------------------------------------------------

phase_identity() {
  if [ "${1:-}" != --force ] && git config --file "$IDENTITY_FILE" user.email >/dev/null 2>&1; then
    info "git identity: $(git config --file "$IDENTITY_FILE" user.name) <$(git config --file "$IDENTITY_FILE" user.email)>"
    return 0
  fi
  local name email
  name="${SETUP_GIT_NAME:-$(git config --file "$HOME/.gitconfig" user.name 2>/dev/null || true)}"
  email="${SETUP_GIT_EMAIL:-$(git config --file "$HOME/.gitconfig" user.email 2>/dev/null || true)}"
  if interactive; then
    info "Git identity for this machine (stored locally in $IDENTITY_FILE, never committed)"
    name="$(ask "Name" "$name")"
    email="$(ask "Email" "$email")"
  fi
  if [ -z "$name" ] || [ -z "$email" ]; then
    warn "no git identity set"
    note "Set your git identity: setup identity"
    return 0
  fi
  mkdir -p "$STATE_DIR"
  git config --file "$IDENTITY_FILE" user.name "$name"
  git config --file "$IDENTITY_FILE" user.email "$email"
  info "git identity: $name <$email>"
  if [ -f "$HOME/.gitconfig" ]; then
    note "$HOME/.gitconfig still exists and overrides the managed git config. Move anything you need into the repo, then delete it."
  fi
}

# --- Secrets (full profile only) ---------------------------------------------

setup_signing() {
  local sock="$1" keys choice key signer=/opt/1Password/op-ssh-sign
  if git config --file "$IDENTITY_FILE" gpg.format >/dev/null 2>&1; then
    info "commit signing already configured"
    return 0
  fi
  keys="$(SSH_AUTH_SOCK="$sock" ssh-add -L 2>/dev/null || true)"
  if [ -z "$keys" ] || ! printf '%s' "$keys" | grep -q '^ssh-'; then
    note "No SSH keys in 1Password yet. Create one, then run 'setup secrets' to enable commit signing."
    return 0
  fi
  [ -x "$signer" ] || { warn "$signer not found; skipping commit signing"; return 0; }
  info "SSH keys in 1Password:"
  printf '%s\n' "$keys" | awk '{ printf "      %d) %s %s\n", NR, $1, $3 }'
  choice="$(ask "Key to sign commits with (0 to skip)" 1)"
  [ "$choice" = 0 ] && return 0
  key="$(printf '%s\n' "$keys" | sed -n "${choice}p")"
  [ -n "$key" ] || { warn "no key number $choice"; return 0; }
  git config --file "$IDENTITY_FILE" user.signingkey "$key"
  git config --file "$IDENTITY_FILE" gpg.format ssh
  git config --file "$IDENTITY_FILE" gpg.ssh.program "$signer"
  git config --file "$IDENTITY_FILE" commit.gpgsign true
  note "Commit signing is on. Add the key to GitHub as a signing key (Settings > SSH and GPG keys)."
}

switch_remote_to_ssh() {
  local url new
  url="$(git_s remote get-url origin 2>/dev/null)" || return 0
  case "$url" in
    https://github.com/*) new="git@github.com:${url#https://github.com/}" ;;
    *) return 0 ;;
  esac
  if GIT_SSH_COMMAND="ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new" \
    git ls-remote "$new" >/dev/null 2>&1; then
    git_s remote set-url origin "$new"
    info "origin now uses SSH: $new"
  else
    note "Couldn't reach GitHub over SSH. Add your 1Password SSH key to GitHub, then run 'setup secrets' again."
  fi
}

phase_secrets() {
  if [ "$PROFILE" != full ]; then
    info "skipped: the $PROFILE profile has no personal secrets"
    return 0
  fi
  if ! interactive; then
    info "skipped (non-interactive)"
    note "1Password isn't set up yet: run 'setup secrets'"
    return 0
  fi
  if [ "$GUI" = 0 ]; then
    info "No desktop session: 1Password's SSH agent needs the desktop app."
    note "On this machine, use 'op account add' for CLI access, or forward your SSH agent from another device."
    return 0
  fi
  if ! confirm "Set up 1Password now?"; then
    note "1Password isn't set up yet: run 'setup secrets'"
    return 0
  fi
  command -v 1password >/dev/null || die "1Password isn't installed (did the system phase fail?)"
  pgrep -x 1password >/dev/null || (nohup 1password >/dev/null 2>&1 &)
  info "In 1Password: sign in, then open Settings > Developer and turn on:"
  info "  - Use the SSH agent"
  info "  - Integrate with 1Password CLI"
  read -r -p "    Press Enter when done... " _

  local sock="$HOME/.1password/agent.sock"
  if [ ! -S "$sock" ]; then
    warn "SSH agent socket not found at $sock"
    note "1Password's SSH agent isn't on: run 'setup secrets' after turning it on"
    return 0
  fi
  if op account list 2>/dev/null | grep -q .; then
    info "1Password CLI: connected"
  else
    note "1Password CLI isn't connected: turn on CLI integration in 1Password, then run 'op account list'"
  fi
  setup_signing "$sock"
  switch_remote_to_ssh
}

# --- Summary -----------------------------------------------------------------

print_summary() {
  local show_manual="${1:-0}" p f line
  step "Summary"
  if [ "${#FAILED[@]}" -eq 0 ]; then
    info "All phases succeeded."
  else
    warn "failed phases: ${FAILED[*]} (see the log). Fix the cause, then rerun the same 'setup' command."
  fi
  if [ -s "$RUN_NOTES" ]; then
    info "Notes:"
    sed 's/^/      - /' "$RUN_NOTES"
  fi
  if [ "$show_manual" = 1 ]; then
    info "Manual steps:"
    for p in $(profile_chain); do
      f="$SETUP_DIR/packages/manual/$p.txt"
      [ -f "$f" ] || continue
      while IFS= read -r line; do
        case "$line" in
          "[gui] "*) if [ "$GUI" = 1 ]; then printf '      [ ] %s\n' "${line#\[gui\] }"; fi ;;
          *) printf '      [ ] %s\n' "$line" ;;
        esac
      done < <(read_list "$f")
    done
  fi
  [ -n "${LOG_FILE:-}" ] && info "Log: $LOG_FILE"
  [ "${#FAILED[@]}" -eq 0 ]
}
