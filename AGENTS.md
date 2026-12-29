# Agent notes for this repo

Design spec for `~/.setup`. For routine tasks (track/untrack software, push, update, upgrade), follow the `setup` skill (`ai/skills/setup/SKILL.md`).

## How it works

- `init.sh` is the bootstrap stub, served by a redirect from `setup.alexandercurtiss.com` to the raw file on `stable`. It must stay POSIX sh, safe to pipe (all logic in `main()`, called on the last line), and must read prompts from `/dev/tty`.
- `bin/setup` (bash, with `lib/`) runs the install phases: system packages → Nix → `home-manager switch --impure` → GPU drivers → git identity → secrets (`full` only) → summary checklist. Every phase must be idempotent.
- Before any phase, the CLI symlinks itself to `~/.local/bin/setup` (`link_cli`), so `setup` works even when a later phase fails. Don't move it into Home Manager.
- No per-host config. Distro, arch, WSL, and desktop session are detected at runtime and passed to Home Manager as env vars (hence `--impure`). `home/gui.nix` only loads when a desktop is detected.
- After Home Manager, `gpu_setup` runs its `non-nixos-gpu-setup` script with sudo when `/run/opengl-driver` is missing or stale, so Nix GUI apps can use the GPU.
- `phase_apparmor` installs `config/apparmor/nix-bwrap` to `/etc/apparmor.d/` (with sudo) on systems that restrict unprivileged user namespaces (Ubuntu 24.04+), so Nix `buildFHSEnv` apps can run their bubblewrap sandbox. Other systems skip it.
- Flatpaks install in the background after `setup apply` returns (`flatpak-managed-install` user service; `journalctl --user -u flatpak-managed-install -f` to watch).
- Nix only sees git-tracked files: `git add` new files before `setup check`/`apply`.

## Never commit

Machine state lives outside the repo: `~/.config/setup/machine.env` (profile), `~/.config/setup/identity.gitconfig` (name, email, signing key), and logs in `~/.local/state/setup/`. Never commit identity, tokens, or secrets. A gitleaks pre-commit hook backs this up.

## Tool placement

Use the first tier that can manage the software properly:

**Home Manager > Flatpak (`home/flatpak.nix`) > apt/dnf (`packages/`) > curl installer (`packages/curl/`)**

Drop a tier when the app needs system integration it can't provide (root daemon, setuid, polkit, browser integration), runs badly from it (GPU apps under Nix on non-NixOS, dev tools in the Flatpak sandbox), or isn't packaged there. System packages go in both the apt and dnf lists.

### Exceptions

Everything not in Home Manager must be listed here with its reason.

| Package | Tool | Profile | Reason |
|---|---|---|---|
| Flatpak runtime | system | work (GUI) | Needed to run Flatpaks |
| zsh (binary only) | system | work | Login shell must be in `/etc/shells`; config is in Home Manager |
| Docker Engine | system (Docker repo) | work | Root daemon, `docker` group |
| 1Password desktop + CLI | system (1Password repo) | full | Browser integration and system auth |
| Tailscale | system (Tailscale repo) | full | Root daemon (`tailscaled`) |
| Zoom | Flatpak | full (GUI) | nixpkgs build runs poorly outside NixOS |
| Discord | Flatpak | full (GUI) | As above |
| Signal | Flatpak | full (GUI) | Electron; runs poorly from Nix outside NixOS |
| Blender | Flatpak | full (GUI) | Needs GPU; avoids nixGL wrapping |
| Steam | Flatpak | full (GUI) | Avoids i386 system libraries |
| KDE Plasma | not installed | n/a | Comes with the distro; only config is managed |
| PowerPoint | not installed | n/a | No Linux build; web app, listed in the summary |

If VSCode misbehaves from Nix, fall back to Microsoft's system repo, not Flatpak.

### Trying things out

`~/.config/setup/local.nix`, if present, is a Home Manager module loaded on top of the profile (`localModule` in `flake.nix`). It lives with the other machine state, so it is never committed and never syncs. Use it to trial an app before deciding where it belongs:

- **Try:** add it there (`home.packages`, `services.flatpak.packages`, anything a module can set), then `setup apply`.
- **Drop:** delete it and `setup apply`; Home Manager and nix-flatpak remove what they stop managing.
- **Keep:** move it into the repo per Tool placement, and push.

It receives the same `host` and `pkgs` as the repo's modules. Being declared, its contents don't show up in `setup audit`.

## Config sync

- **Hand-written config** (shell, git, editors): declared in Nix (`home/programs/`, `home/dotfiles/`). Read-only on disk.
- **App-written config** (VSCode, Vicinae, Claude Code settings, chosen KDE files): lives in `config/` or `ai/`, out-of-store symlinked into place so UI changes show up as a `git diff`. Track real preferences only, not caches or window state. Apps that replace the file break the symlink; `setup status` flags this.
- **Agent config** (`home/ai.nix`): `ai/global-instructions.md` → `~/.claude/CLAUDE.md`, `ai/claude/settings.json` → `~/.claude/settings.json`, and each `ai/skills/<name>/` → `~/.claude/skills/<name>`. Skills are linked one by one; never touch `~/.claude/skills/synced/`.

## Branches

Commit to `main`. Devices pull `stable`, which only fast-forwards (via `setup promote`) to a `main` commit that applied successfully on this machine. Never force-push or rewrite `stable`.

## Testing

CI runs `setup install --profile work --yes` twice on Ubuntu, Debian, and Fedora containers (the second run must change nothing), plus `shellcheck` and `nix flake check`. The `full` profile and GUI are tested by hand.
