# shellcheck shell=bash disable=SC2034
# (The *_packages variables are read by lib/phases.sh.)
# Tailscale from Tailscale's repo (tailscaled is a root daemon).
apt_packages=(tailscale)
dnf_packages=(tailscale)

repo_apt() {
  [ -f /etc/apt/sources.list.d/tailscale.list ] && return 0
  local family=debian
  case " $DISTRO_ID ${ID_LIKE:-} " in *" ubuntu "*) family=ubuntu ;; esac
  local base="https://pkgs.tailscale.com/stable/$family/$DISTRO_CODENAME"
  "${SUDO[@]}" curl -fsSL "$base.noarmor.gpg" -o /usr/share/keyrings/tailscale-archive-keyring.gpg
  curl -fsSL "$base.tailscale-keyring.list" | "${SUDO[@]}" tee /etc/apt/sources.list.d/tailscale.list >/dev/null
}

repo_dnf() {
  [ -f /etc/yum.repos.d/tailscale.repo ] && return 0
  "${SUDO[@]}" curl -fsSL https://pkgs.tailscale.com/stable/fedora/tailscale.repo -o /etc/yum.repos.d/tailscale.repo
}

post_install() {
  if [ "$SYSTEMD" = 1 ] && ! systemctl is-enabled --quiet tailscaled 2>/dev/null; then
    "${SUDO[@]}" systemctl enable --now tailscaled
  fi
}
