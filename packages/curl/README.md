Last-resort installers for when Nix or Flatpack can't manage the tool.
Configure using one script per tool in `<profile>/<name>.sh`, then add
a row to the exceptions table in the repo's AGENTS.md.

```bash
# shellcheck shell=bash
gui_only=0 # 1: skip on servers and WSL
is_installed() { command -v tool >/dev/null; }
do_install() { curl -fsSL https://example.com/install.sh | bash; }
```
