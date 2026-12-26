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
  # NixOS blues stand in for the six base16 accents when the host has no Stylix theme.
  colors =
    if stylix == null
    then
      lib.genAttrs ["base08" "base09" "base0A" "base0B" "base0C" "base0E"] (accent:
        if builtins.elem accent ["base08" "base0A" "base0C"]
        then "7ebae4"
        else "5277c3")
    else stylix.colors;
  # The NixOS snowflake, with each lambda in one of the theme's accent colors.
  logo = pkgs.writeText "documentation-logo.svg" ''
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="154 56.5 134 134">
      <g fill-rule="evenodd">
        <path d="m194.168 125.017 32.017 55.46-14.714.138-8.548-14.9-8.608 14.82-7.31-.003-3.745-6.468 12.265-21.09-8.707-15.15z" fill="#${colors.base0C}"/>
        <path d="m205.725 102.173-32.022 55.458-7.476-12.674 8.63-14.852-17.14-.046-3.653-6.332 3.73-6.478 24.396.078 8.769-15.117z" fill="#${colors.base0E}"/>
        <path d="m208.18 146.506 64.04.003-7.238 12.812-17.178-.048 8.53 14.866-3.657 6.33-7.475.008-12.131-21.166-17.474-.036z" fill="#${colors.base0B}"/>
        <path d="m245.453 122.202-32.017-55.46 14.714-.138 8.548 14.9 8.608-14.82 7.31.002 3.745 6.47-12.265 21.088 8.707 15.151z" fill="#${colors.base09}"/>
        <path d="m231.352 100.578-64.038-.003 7.237-12.812 17.178.047-8.53-14.865 3.657-6.33 7.475-.008 12.131 21.166 17.474.035z" fill="#${colors.base08}"/>
        <path d="M233.858 145.039 265.88 89.58l7.476 12.673-8.63 14.853 17.14.045 3.652 6.333-3.73 6.477-24.396-.077L248.624 145z" fill="#${colors.base0A}"/>
      </g>
    </svg>
  '';
  # A custom Zensical color scheme built from the base16 palette.
  stylesheet = let
    c = name: "#${stylix.colors.${name}}";
    font = family: fallback: "\"${family.name}\", ${fallback}";
  in
    pkgs.writeText "stylix.css" ''
      [data-md-color-scheme="stylix"] {
        color-scheme: ${
        if stylix.polarity == "light"
        then "light"
        else "dark"
      };
        --md-text-font-family: ${font stylix.fonts.sansSerif "sans-serif"};
        --md-code-font-family: ${font stylix.fonts.monospace "monospace"};

        --md-default-fg-color: ${c "base05"};
        --md-default-fg-color--light: ${c "base04"};
        --md-default-fg-color--lighter: ${c "base03"};
        --md-default-fg-color--lightest: ${c "base02"};
        --md-default-bg-color: ${c "base00"};
        --md-default-bg-color--light: ${c "base01"};
        --md-default-bg-color--lighter: ${c "base02"};
        --md-default-bg-color--lightest: ${c "base03"};

        --md-primary-fg-color: ${c "base01"};
        --md-primary-fg-color--light: ${c "base02"};
        --md-primary-fg-color--dark: ${c "base00"};
        --md-primary-bg-color: ${c "base05"};
        --md-primary-bg-color--light: ${c "base04"};
        --md-accent-fg-color: ${c "base0E"};
        --md-accent-fg-color--transparent: ${c "base0E"}1a;
        --md-accent-bg-color: ${c "base00"};
        --md-accent-bg-color--light: ${c "base01"};

        --md-typeset-color: ${c "base05"};
        --md-typeset-a-color: ${c "base0D"};
        --md-typeset-mark-color: ${c "base0A"}4d;
        --md-typeset-kbd-color: ${c "base02"};
        --md-typeset-kbd-accent-color: ${c "base03"};
        --md-typeset-kbd-border-color: ${c "base01"};
        --md-typeset-table-color: ${c "base03"};
        --md-typeset-table-color--light: ${c "base01"};
        --md-admonition-fg-color: ${c "base05"};
        --md-admonition-bg-color: ${c "base00"};
        --md-footer-fg-color: ${c "base05"};
        --md-footer-fg-color--light: ${c "base04"};
        --md-footer-fg-color--lighter: ${c "base03"};
        --md-footer-bg-color: ${c "base01"};
        --md-footer-bg-color--dark: ${c "base00"};

        --md-code-fg-color: ${c "base05"};
        --md-code-bg-color: ${c "base01"};
        --md-code-bg-color--light: ${c "base02"};
        --md-code-bg-color--lighter: ${c "base03"};
        --md-code-hl-color: ${c "base0A"};
        --md-code-hl-color--light: ${c "base0A"}1a;
        --md-code-hl-number-color: ${c "base09"};
        --md-code-hl-special-color: ${c "base0F"};
        --md-code-hl-function-color: ${c "base0D"};
        --md-code-hl-constant-color: ${c "base09"};
        --md-code-hl-keyword-color: ${c "base0E"};
        --md-code-hl-string-color: ${c "base0B"};
        --md-code-hl-name-color: ${c "base05"};
        --md-code-hl-operator-color: ${c "base0C"};
        --md-code-hl-punctuation-color: ${c "base04"};
        --md-code-hl-comment-color: ${c "base03"};
        --md-code-hl-generic-color: ${c "base04"};
        --md-code-hl-variable-color: ${c "base08"};
      }

      [data-md-color-scheme="stylix"] :is(.md-header__title, h1, h2, h3, h4, h5, h6) {
        color: ${c "base06"};
      }
    '';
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
  config = (pkgs.formats.toml {}).generate "zensical.toml" {
    project = {
      site_name = "${name} documentation";
      docs_dir = "docs";
      site_dir = "site";
      use_directory_urls = false;
      # Search workers require HTTP; these sites open directly from local files.
      plugins.search.enabled = false;
      theme.font = false;
      theme.favicon = "assets/logo.svg";
      theme.logo = "assets/logo.svg";
      theme.palette =
        if stylix != null
        then [
          {
            scheme = "stylix";
            primary = "custom";
            accent = "custom";
          }
        ]
        else [
          {
            media = "(prefers-color-scheme: light)";
            scheme = "default";
            toggle = {
              icon = "lucide/sun";
              name = "Switch to dark mode";
            };
          }
          {
            media = "(prefers-color-scheme: dark)";
            scheme = "slate";
            toggle = {
              icon = "lucide/moon";
              name = "Switch to light mode";
            };
          }
        ];
      extra_css = lib.optional (stylix != null) "assets/stylix.css";
      nav =
        [
          {Home = "index.md";}
          {"Imperative steps" = "imperative-steps.md";}
          {State = "state.md";}
          {"Common argument reference" = "module-reference.md";}
        ]
        ++ lib.optional (pages != {}) {
          Modules = lib.mapAttrsToList (moduleName: _: {${moduleName} = "modules/${moduleName}.md";}) pages;
        };
    };
  };
  # Keep Markdown sources separately buildable from the rendered local-file site.
  source = pkgs.linkFarm "${name}-documentation-source" ([
      {
        name = "docs/assets/logo.svg";
        path = logo;
      }
      {
        name = "zensical.toml";
        path = config;
      }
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
    ++ lib.optional (stylix != null) {
      name = "docs/assets/stylix.css";
      path = stylesheet;
    }
    ++ map (file: file // {name = "docs/${file.name}";}) moduleFiles);
  site =
    pkgs.runCommand "${name}-documentation-html" {
      nativeBuildInputs = [pkgs.zensical];
    } ''
      cp -rL ${source}/. .
      chmod -R u+w .
      zensical build --clean
      # The server error page uses root-relative assets and has no role in local navigation.
      rm site/404.html
      mkdir -p "$out/share/doc/${name}"
      cp -r site/. "$out/share/doc/${name}/"
    '';
  indexPath = "${site}/share/doc/${name}/index.html";
  openDocs = pkgs.writeShellApplication {
    name = "open-docs";
    text = ''
      exec ${lib.getExe pkgs.lynx} "$@" ${lib.escapeShellArg indexPath}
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
