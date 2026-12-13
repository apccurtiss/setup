#!/bin/sh
main() {
  set -eu
  repo="${SETUP_REPO:-https://github.com/apccurtiss/setup.git}"
  dir="${SETUP_DIR:-$HOME/.setup}"

  sudo=""
  [ "$(id -u)" -eq 0 ] || sudo="sudo"

  need=""
  command -v git >/dev/null 2>&1 || need="$need git"
  command -v curl >/dev/null 2>&1 || need="$need curl"
  if [ -n "$need" ]; then
    echo "[*] Installing:$need"
    if command -v apt-get >/dev/null 2>&1; then
      $sudo apt-get update -qq
      # shellcheck disable=SC2086
      $sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq $need ca-certificates
    elif command -v dnf >/dev/null 2>&1; then
      # shellcheck disable=SC2086
      $sudo dnf install -y -q $need
    else
      echo "[!] error: unsupported distro (need Debian, Ubuntu, or Fedora)" >&2
      exit 1
    fi
  fi

  if [ -d "$dir/.git" ]; then
    echo "[*] Using existing checkout at $dir"
  else
    echo "[*] Cloning $repo to $dir"
    git clone --quiet "$repo" "$dir"
    # Work on a local main that starts at stable and pushes to origin/main.
    git -C "$dir" checkout --quiet -B main origin/stable
    git -C "$dir" branch --quiet --set-upstream-to=origin/main main
  fi

  # Give the installer the terminal so confirmation prompts work
  if [ -t 0 ]; then
    exec "$dir/bin/setup" install "$@"
  elif (exec </dev/tty) 2>/dev/null; then
    exec "$dir/bin/setup" install "$@" </dev/tty
  else
    exec "$dir/bin/setup" install "$@" </dev/null
  fi
}

main "$@"
