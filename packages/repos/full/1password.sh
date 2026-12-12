# shellcheck shell=bash disable=SC2034
# (The *_packages variables are read by lib/phases.sh.)
# 1Password desktop app and CLI.
apt_packages=(1password-cli)
dnf_packages=(1password-cli)
if [ "$GUI" = 1 ]; then
  apt_packages+=(1password)
  dnf_packages+=(1password)
fi

repo_apt() {
  # The 1Password package also writes its own .sources file; either means the repo exists.
  if compgen -G '/etc/apt/sources.list.d/1password.*' >/dev/null; then return 0; fi
  local key=https://downloads.1password.com/linux/keys/1password.asc
  local policy=/etc/debsig/policies/AC2D62742012EA22
  local debsig=/usr/share/debsig/keyrings/AC2D62742012EA22
  curl -fsS "$key" | "${SUDO[@]}" gpg --dearmor --yes --output /usr/share/keyrings/1password-archive-keyring.gpg
  echo "deb [arch=$DEB_ARCH signed-by=/usr/share/keyrings/1password-archive-keyring.gpg] https://downloads.1password.com/linux/debian/$DEB_ARCH stable main" |
    "${SUDO[@]}" tee /etc/apt/sources.list.d/1password.list >/dev/null
  "${SUDO[@]}" mkdir -p "$policy" "$debsig"
  curl -fsS https://downloads.1password.com/linux/debian/debsig/1password.pol |
    "${SUDO[@]}" tee "$policy/1password.pol" >/dev/null
  curl -fsS "$key" | "${SUDO[@]}" gpg --dearmor --yes --output "$debsig/debsig.gpg"
}

repo_dnf() {
  [ -f /etc/yum.repos.d/1password.repo ] && return 0
  "${SUDO[@]}" rpm --import https://downloads.1password.com/linux/keys/1password.asc
  # shellcheck disable=SC2016  # $basearch is a dnf variable
  printf '[1password]\nname=1Password Stable Channel\nbaseurl=https://downloads.1password.com/linux/rpm/stable/$basearch\nenabled=1\ngpgcheck=1\nrepo_gpgcheck=1\ngpgkey=https://downloads.1password.com/linux/keys/1password.asc\n' |
    "${SUDO[@]}" tee /etc/yum.repos.d/1password.repo >/dev/null
}
