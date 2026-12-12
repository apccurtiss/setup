# Setup

Sets up my devices. If you're reading this and you're not Alex this probably isn't useful to you.

| Profile | Contents |
|---|---|
| `work` | Dev tooling: shell, terminal, editor config, etc. |
| `full` | `work` + personal apps and secrets. |

## Install

```sh
curl -fsSL https://setup.alexandercurtiss.com | sh -s -- --profile full
```

Clones the repo to `~/.setup` and installs everything. On a machine set up by hand, run `setup audit` first to see what isn't tracked yet.

## Commands

```sh
setup update     # pull the latest stable config and apply it
setup apply      # apply the local checkout (after editing it)
setup status     # local edits, ahead/behind remote, drift
setup audit      # installed software the repo doesn't track
setup check      # lint and evaluate without applying
setup promote    # fast-forward `stable` to `main` after a successful apply
setup upgrade    # bump pinned versions, then apply
setup secrets    # (re)run the 1Password/signing setup
setup identity   # (re)set this machine's git name and email
```

## Making changes

Ideally, ask an agent.

If that doesn't work, edit `~/.setup` manually, then:

```sh
setup apply && git commit && git push && setup promote
```

Other machines pick it up with `setup update`. 

## Design

Design notes and rules for agents are in [`AGENTS.md`](AGENTS.md).
