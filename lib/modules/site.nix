# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Renders a directory of Markdown files with the Astro project in _site.
{
  lib,
  pkgs,
  name,
  title,
  # Directory with index.md; page IDs are paths below it without the extension.
  docs,
  # List of {title, pages = [{id, title}]}; a null title leaves out the group heading.
  nav,
  repository ? null,
  # Colors, fonts, and polarity from Stylix, or null for the light and dark fallback palette.
  stylix ? null,
  # Render page/index.html for a web server instead of page.html for local files.
  directoryUrls ? false,
  # Directory below $out that holds the site.
  prefix ? "",
}: let
  # NixOS blues stand in for the six base16 accents when there is no Stylix theme.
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
  baseNames = map (digit: "base0${digit}") (lib.stringToCharacters "0123456789ABCDEF");
  theme = pkgs.writeText "theme.css" ''
    :root {
      color-scheme: ${
      if stylix.polarity == "light"
      then "light"
      else "dark"
    };
      --sans: "${stylix.fonts.sansSerif.name}", sans-serif;
      --mono: "${stylix.fonts.monospace.name}", monospace;
      ${lib.concatMapStringsSep "\n  " (base: "--${base}: #${colors.${base}};") baseNames}
    }
  '';
  settings = pkgs.writeText "site.json" (builtins.toJSON {inherit title nav repository directoryUrls;});
  # The lock file carries every hash, so dependency updates need no Nix change.
  nodeModules = pkgs.importNpmLock.buildNodeModules {
    npmRoot = ./_site;
    inherit (pkgs) nodejs;
  };
in
  pkgs.runCommand "${name}-documentation-html" {
    nativeBuildInputs = [pkgs.nodejs];
    env.ASTRO_TELEMETRY_DISABLED = "1";
  } ''
    export HOME=$TMPDIR
    cp -r ${./_site} site
    chmod -R u+w site
    cd site
    cp -rL ${docs} docs
    chmod -R u+w docs
    mkdir -p public/assets
    cp ${logo} public/assets/logo.svg
    cp ${settings} site.json
    ${lib.optionalString (stylix != null) "cp ${theme} src/theme.css"}
    ln -s ${nodeModules}/node_modules node_modules
    node node_modules/astro/bin/astro.mjs build
    mkdir -p "$out/${prefix}"
    cp -r dist/. "$out/${prefix}/"
  ''
