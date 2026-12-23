---
name: setup
description: Manage the user's cross-device environment config repo (~/.setup). Use when the user wants to install, track, or add a tool, app, package, dotfile, app setting, or agent skill so it is on all their machines; stop tracking or remove one; push or sync local config changes to their other devices; pull, update, or apply the latest config on this machine; or bump pinned versions of their tools.
---

# Setup config repo

The user's machines are configured from one git repo at `~/.setup` (override: `$SETUP_DIR`). Its `AGENTS.md` is the design spec and is authoritative. Read it before changing anything, especially "Tool placement" and its exceptions table.

Key facts:
- Profiles: `work` (shared dev environment, no personal secrets) and `full` (`work` + personal). The current machine's profile is in `~/.config/setup/machine.env`.
- `main` gets commits. `stable` is what devices pull. `stable` only fast-forwards to commits that applied successfully.
- The `setup` CLI does the machine-side work: `apply`, `update`, `status`, `audit`, `check`, `promote`, `upgrade`, `secrets`, `identity`. Use it rather than reimplementing its steps.
- Nix only sees files git tracks. `git add` every new file the config uses (`.nix` modules, dotfiles, skill directories) before `setup check` or `setup apply`.

## Rules

- Never commit identity (names, emails, keys), tokens, or anything from `~/.config/setup/`. Before any commit, read the full staged diff for secrets and personal data. Config files changed through an app's UI are the usual source.
- Never force-push, rewrite `stable`, or promote a commit that hasn't applied successfully on this machine.
- Don't run `setup update` or `setup upgrade` while `~/.setup` has uncommitted changes; ask what to do with them first.
- If the right profile for a new item is unclear, ask. Default: a dev tool usable at work goes in `work`; personal apps and accounts go in `full`. Anything tied to the personal 1Password is `full` only.
- Desktop-only items go behind the GUI module (`home/gui.nix`, or GUI-only Flatpaks) so servers and WSL skip them.

## Track a new dependency

1. **Pick the tier.** Choose the first one that can manage it properly:
   1. Home Manager: check with `nix search nixpkgs#<name>` (or `nix eval nixpkgs#<name>.meta.description`). Prefer `programs.<name>` modules when Home Manager has one, so config is declared too.
   2. Flatpak: GUI apps that run badly from Nix outside NixOS. Check that it's on Flathub with `flatpak search <name>`.
   3. System package (apt and dnf): needs a root daemon, setuid, polkit, or browser integration; or isn't in the tiers above. Find the package name for **both** families and add it to both lists. If a third-party repo is needed, add `packages/repos/<profile>/<name>.sh`, following the existing scripts (`apt_packages`, `dnf_packages`, `repo_apt`, `repo_dnf`, optional `post_install`).
   4. curl installer: last resort. Add `packages/curl/<profile>/<name>.sh` per `packages/curl/README.md`, with an `is_installed` check so reruns are no-ops.
2. **Add it.**
   - Home Manager: add it to `home/work.nix` or `home/full.nix`, or to a new `home/programs/<name>.nix` module if it has config.
   - Flatpak: add it to `home/flatpak.nix`.
   - System: add it to `packages/{apt,dnf}/<profile>.txt`.
   - Anything outside Home Manager also gets a row in the `AGENTS.md` exceptions table with the reason.
3. **Config files.** If the app's config is hand-written, declare it in Nix. If the app writes its own config from a UI, move the file into `config/` and link it with an out-of-store symlink. Track only real preferences, not caches or window state.
4. **Agent skills** go in `ai/skills/<name>/SKILL.md`. After `git add` and `setup apply`, it is linked to `~/.claude/skills/<name>`. If the skill already exists as a plain directory in `~/.claude/skills/`, move it into the repo first (never touch `~/.claude/skills/synced/`).
5. **Apply and verify.** Run `setup check`, then `setup apply`, and confirm the tool runs. If the app was previously installed by hand, tell the user which duplicate to remove.
6. Then run "Push changes" below, unless the user only wanted it locally for now.

**Untracking** is the reverse. Remove the entry, its config, and its exceptions-table row. Run `setup apply`. Home Manager and Flatpak remove it automatically; for system packages, uninstall it explicitly with `apt remove` or `dnf remove` after confirming with the user.

## Trial a tool on this machine only

When the user wants to try something without syncing it, add it to `~/.config/setup/local.nix` (a Home Manager module; create it if missing, with a comment per entry saying it's a trial) and run `setup apply`. Nothing there is committed, so there is no push step. To drop it, remove the entry and apply. To keep it, move it into the repo using "Track a new dependency" and remove it from `local.nix`.

## Push changes

1. `cd ~/.setup && git status && git diff`. Summarize the changes for the user, including any from app UIs, and point out anything machine-specific that shouldn't sync.
2. Check for secrets and personal data (see Rules). If any slipped in, stop and ask.
3. Make sure the changes are applied: run `setup check` and `setup apply`. Both must succeed.
4. Commit on `main` with a message naming what changed. Then `git pull --rebase origin main` and `git push origin main`.
5. Run `setup promote` to fast-forward `stable`. Tell the user other devices pick it up with `setup update`.

## Pull and apply the latest config

1. Run `setup status`. If there are uncommitted local changes, offer to push them first (above) or set them aside. Never discard them without asking.
2. Run `setup update`. It pulls `stable` and applies it.
3. Report what changed (`git log --oneline <old>..<new>`), any failed phase from the summary, and any manual steps it printed.

## Bump pinned versions

1. Run `setup upgrade`. It updates `flake.lock`, Flatpaks, and system packages, then applies.
2. Summarize notable version changes (`git diff flake.lock`, plus the Home Manager build output) and verify the key tools still start.
3. Push the `flake.lock` change via "Push changes". If something broke, revert `flake.lock` with `git checkout flake.lock && setup apply` and report what failed.

## Find untracked software

When the user asks what's on this machine but not in the repo, or is preparing to wipe it, run `setup audit`. Go through the results with them and track or drop each item.
