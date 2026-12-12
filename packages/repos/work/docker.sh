# shellcheck shell=bash disable=SC2034
# (The *_packages variables are read by lib/phases.sh.)
# Docker Engine from Docker's repo.
apt_packages=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin)
dnf_packages=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin)

repo_apt() {
  [ -f /etc/apt/sources.list.d/docker.sources ] && return 0
  local family=debian
  case " $DISTRO_ID ${ID_LIKE:-} " in *" ubuntu "*) family=ubuntu ;; esac
  "${SUDO[@]}" install -m 0755 -d /etc/apt/keyrings
  "${SUDO[@]}" curl -fsSL "https://download.docker.com/linux/$family/gpg" -o /etc/apt/keyrings/docker.asc
  "${SUDO[@]}" chmod a+r /etc/apt/keyrings/docker.asc
  printf 'Types: deb\nURIs: https://download.docker.com/linux/%s\nSuites: %s\nComponents: stable\nArchitectures: %s\nSigned-By: /etc/apt/keyrings/docker.asc\n' \
    "$family" "$DISTRO_CODENAME" "$DEB_ARCH" | "${SUDO[@]}" tee /etc/apt/sources.list.d/docker.sources >/dev/null
}

repo_dnf() {
  [ -f /etc/yum.repos.d/docker-ce.repo ] && return 0
  "${SUDO[@]}" curl -fsSL https://download.docker.com/linux/fedora/docker-ce.repo -o /etc/yum.repos.d/docker-ce.repo
}

post_install() {
  if [ "$SYSTEMD" = 1 ] && ! systemctl is-enabled --quiet docker 2>/dev/null; then
    "${SUDO[@]}" systemctl enable --now docker
  fi
  if [ "$USER" != root ] && ! id -nG "$USER" | grep -qw docker; then
    "${SUDO[@]}" usermod -aG docker "$USER"
    note "Log out and back in to use docker without sudo."
  fi
}
