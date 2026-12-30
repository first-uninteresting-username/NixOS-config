# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Reads a base16 scheme from tinted-theming/schemes and renders templates with it.
{
  lib,
  schemes,
  scheme,
}: let
  lines = lib.splitString "\n" (builtins.readFile "${schemes}/base16/${scheme}.yaml");
  # The scheme files are flat YAML, so matching lines avoids building a YAML parser during
  # evaluation.
  matches = regex: builtins.filter (match: match != null) (map (builtins.match regex) lines);
  field = name: default: let
    found = matches ''${name}:[[:space:]]*"([^"]*)".*'';
  in
    if found == []
    then default
    else builtins.head (builtins.head found);

  names = map (digit: "base0${digit}") (lib.stringToCharacters "0123456789ABCDEF");
  parsed = builtins.listToAttrs (map (match:
      lib.nameValuePair (builtins.elemAt match 0) (lib.toLower (builtins.elemAt match 1)))
    (matches ''[[:space:]]+(base0[0-9A-F]):[[:space:]]*"?#?([0-9a-fA-F]{6})"?.*''));
  missing = lib.subtractLists (builtins.attrNames parsed) names;
  hex =
    lib.throwIf (missing != [])
    "theme: scheme '${scheme}' lacks ${lib.concatStringsSep ", " missing}"
    parsed;

  channels = color: {
    r = builtins.substring 0 2 color;
    g = builtins.substring 2 2 color;
    b = builtins.substring 4 2 color;
  };
in rec {
  inherit hex;
  slug = scheme;
  name = field "name" scheme;
  author = field "author" "";
  # "dark" or "light".
  polarity = field "variant" "dark";

  # The same colors as CSS values, such as "#282828".
  css = lib.mapAttrs (_: color: "#${color}") hex;
  # Red, green, and blue as integers from 0 to 255.
  rgb = lib.mapAttrs (_: color: lib.mapAttrs (_: lib.fromHexString) (channels color)) hex;
  # Red, green, and blue as strings from 0 to 1.
  unit = lib.mapAttrs (_: lib.mapAttrs (_: value: toString (value / 255.0))) rgb;

  # Fills the tags of a tinted-theming template: scheme-name, base00-hex, base00-hex-r,
  # base00-rgb-r, base00-dec-r, and so on.
  render = template: let
    tags =
      {
        scheme-name = name;
        scheme-author = author;
        scheme-slug = slug;
        scheme-variant = polarity;
      }
      // lib.concatMapAttrs (base: color:
        {"${base}-hex" = color;}
        // lib.concatMapAttrs (channel: value: {
          "${base}-hex-${channel}" = value;
          "${base}-rgb-${channel}" = toString rgb.${base}.${channel};
          "${base}-dec-${channel}" = unit.${base}.${channel};
        }) (channels color))
      hex;
    text =
      builtins.replaceStrings
      (map (tag: "{{${tag}}}") (builtins.attrNames tags))
      (builtins.attrValues tags)
      (builtins.readFile template);
    unknown = builtins.match ".*(\\{\\{[^}]*}}).*" (lib.replaceStrings ["\n"] [" "] text);
  in
    lib.throwIf (unknown != null)
    "theme: ${baseNameOf template} uses the unsupported tag ${builtins.head unknown}"
    text;
}
