{ config, lib, host, ... }:
let
  # Files are linked into the repo so edits made by agents are reflected here
  link = path: config.lib.file.mkOutOfStoreSymlink "${host.setupDir}/${path}";

  # Each skill is linked individually: ~/.claude/skills also holds skills that
  # Claude Code syncs from the account (`synced/`), which must stay local.
  skills = lib.filterAttrs (_: type: type == "directory") (builtins.readDir ../ai/skills);
in
{
  home.file = {
    ".claude/CLAUDE.md".source = link "ai/global-instructions.md";
    ".claude/settings.json".source = link "ai/claude/settings.json";
  } // lib.mapAttrs'
    (name: _: lib.nameValuePair ".claude/skills/${name}" { source = link "ai/skills/${name}"; })
    skills;
}
