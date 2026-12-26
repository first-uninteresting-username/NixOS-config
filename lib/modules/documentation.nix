# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{
  lib,
  pkgs,
  name,
  pages,
  commonArgs,
  state,
  # Stylix colors, fonts, and polarity of the host, or null when it does not use Stylix.
  stylix ? null,
}: let
  reference = import ./argument-reference.nix {inherit lib pkgs commonArgs;};
  instructions = lib.filterAttrs (_: page: page.imperativeSteps != null) pages;
  # Attribute-set entries name their path and list the remaining upstream settings.
  describe = field: entry:
    if builtins.isString entry
    then "- `${entry}`"
    else let
      settings = builtins.removeAttrs entry [field];
      render = value:
        if builtins.isString value
        then value
        else builtins.toJSON value;
    in
      "- `${entry.${field}}`"
      + lib.optionalString (settings != {})
      " (${lib.concatStringsSep ", " (lib.mapAttrsToList (name: value: "${name}: ${render value}") settings)})";
  stateLists = moduleName:
    builtins.filter (list: list.entries != []) [
      {
        title = "System directories";
        field = "directory";
        entries = state.nixos.${moduleName}.directories or [];
      }
      {
        title = "System files";
        field = "file";
        entries = state.nixos.${moduleName}.files or [];
      }
      {
        title = "Home directories";
        field = "directory";
        entries = state.home.${moduleName}.directories or [];
      }
      {
        title = "Home files";
        field = "file";
        entries = state.home.${moduleName}.files or [];
      }
    ];
  stateModules = builtins.filter (moduleName: stateLists moduleName != []) (builtins.attrNames (state.nixos // state.home));
  statePage = pkgs.writeText "state.md" ''
    # State

    Selected modules declare this state. System paths are absolute; home paths are relative
    to the user's home directory. A selected persistence module decides where it is kept.

    ${
      if stateModules == []
      then "No selected modules declare state."
      else
        lib.concatMapStringsSep "\n\n" (moduleName:
          "## ${moduleName}\n\n"
          + lib.concatMapStringsSep "\n\n" (list: "### ${list.title}\n\n${lib.concatMapStringsSep "\n" (describe list.field) list.entries}")
          (stateLists moduleName))
        stateModules
    }
  '';
  # The caller omits blank pages; only selected modules with content get navigation.
  moduleFiles =
    lib.mapAttrsToList (moduleName: page: {
      name = "modules/${moduleName}.md";
      path = pkgs.writeText "${moduleName}.md" ''
        # ${moduleName}

        ${lib.optionalString (page.docs != null) "## Module docs\n\n${page.docs}\n"}
        ${lib.optionalString (page.imperativeSteps != null) "## Imperative steps\n\n${page.imperativeSteps}\n"}
      '';
    })
    pages;
  index = pkgs.writeText "index.md" ''
    # ${name} documentation

    This site contains documentation for modules selected by this host's IDs.
    Opening it does not execute the manual instructions.

    - [Imperative steps](imperative-steps.md)
    - [State](state.md)
    - [Common argument reference](module-reference.md)

    ## Modules

    ${
      if pages == {}
      then "No selected modules supply documentation."
      else lib.concatMapStringsSep "\n" (moduleName: "- [${moduleName}](modules/${moduleName}.md)") (builtins.attrNames pages)
    }
  '';
  combined = pkgs.writeText "imperative-steps.md" ''
    # Imperative steps

    ${
      if instructions == {}
      then "No selected modules supply imperative steps."
      else lib.concatStringsSep "\n\n" (lib.mapAttrsToList (moduleName: page: "## ${moduleName}\n\n${page.imperativeSteps}") instructions)
    }
  '';
  copyFarm = farmName: entries:
    pkgs.runCommand farmName {} ''
      cp -rL ${pkgs.linkFarm farmName entries} "$out"
    '';
  # Keep Markdown sources separately buildable from the rendered local-file site.
  # Glow resolves symlinks and would list the pages by store path, so these are real files.
  source = copyFarm "${name}-documentation-source" ([
      {
        name = "docs/index.md";
        path = index;
      }
      {
        name = "docs/imperative-steps.md";
        path = combined;
      }
      {
        name = "docs/state.md";
        path = statePage;
      }
      {
        name = "docs/module-reference.md";
        path = reference;
      }
    ]
    ++ map (file: file // {name = "docs/${file.name}";}) moduleFiles);
  site = import ./site.nix {
    inherit lib pkgs name stylix;
    title = "${name} documentation";
    docs = "${source}/docs";
    prefix = "share/doc/${name}";
    nav =
      [
        {
          title = null;
          pages = [
            {
              id = "index";
              title = "Home";
            }
            {
              id = "imperative-steps";
              title = "Imperative steps";
            }
            {
              id = "state";
              title = "State";
            }
            {
              id = "module-reference";
              title = "Common argument reference";
            }
          ];
        }
      ]
      ++ lib.optional (pages != {}) {
        title = "Modules";
        pages = map (title: {
          id = "modules/${title}";
          inherit title;
        }) (builtins.attrNames pages);
      };
  };
  indexPath = "${site}/share/doc/${name}/index.html";
  openDocs = pkgs.writeShellApplication {
    name = "open-docs";
    runtimeInputs = [pkgs.glow];
    text = ''
      cd ${source}/docs
      if [ $# -eq 0 ]; then
        exec glow .
      fi
      for file in "$1.md" "modules/$1.md"; do
        if [ -f "$file" ]; then
          if [ -t 1 ]; then
            exec glow --tui "$file"
          fi
          exec cat "$file"
        fi
      done
      echo "usage: open-docs [PAGE]" >&2
      echo "PAGE is index, imperative-steps, state, module-reference, or a module with a page:" >&2
      (cd modules 2>/dev/null && printf '  %s\n' *.md | sed 's/\.md$//') >&2 || true
      exit 2
    '';
  };
  desktop = pkgs.makeDesktopItem {
    name = "host-documentation";
    desktopName = "${name} documentation";
    comment = "Open the documentation for this host";
    exec = "${lib.getExe' pkgs.xdg-utils "xdg-open"} ${indexPath}";
    icon = "${site}/share/doc/${name}/assets/logo.svg";
    categories = ["Documentation" "Utility"];
    terminal = false;
  };
  package = pkgs.symlinkJoin {
    name = "${name}-documentation";
    paths = [site openDocs desktop];
    meta.mainProgram = "open-docs";
  };
in {
  inherit pages source site openDocs desktop package;
}
