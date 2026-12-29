# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "rea-mcp";
  ids = ["agents" "reverse-engineering"];
  packages = {
    lib,
    pkgs,
    ...
  }: {
    # The npm tarball bundles its runtime dependencies, including prebuilt native modules,
    # so it is installed as published instead of being rebuilt from source.
    default = pkgs.stdenv.mkDerivation (finalAttrs: {
      pname = "rea-agents";
      version = "7.0.0";
      src = pkgs.fetchurl {
        url = "https://registry.npmjs.org/rea-agents/-/rea-agents-${finalAttrs.version}.tgz";
        hash = "sha512-aIQx6EVG94lYF0B6CR9LZY0Su+rfhekljIgEdCrAvB/YwIeL9heJYgDDXvKn/2XIbuggNLAs512JmWmAodGMng==";
      };
      nativeBuildInputs = [pkgs.autoPatchelfHook pkgs.makeWrapper];
      buildInputs = [pkgs.stdenv.cc.cc.lib];
      # Prebuilt modules for musl hosts are never loaded on NixOS.
      autoPatchelfIgnoreMissingDeps = ["libc.so"];
      dontBuild = true;
      installPhase = ''
        runHook preInstall
        mkdir -p $out/lib/rea-agents
        cp -r . $out/lib/rea-agents
        makeWrapper ${lib.getExe pkgs.nodejs_24} $out/bin/rea \
          --add-flags $out/lib/rea-agents/scripts/rea.mjs \
          --set-default GHIDRA_INSTALL_DIR ${pkgs.ghidra}/lib/ghidra \
          --set-default JAVA_HOME ${pkgs.jdk25.home}
        runHook postInstall
      '';
      meta = {
        description = "Reverse engineer anything: binary, JavaScript, .NET and web analysis for agents";
        homepage = "https://rea.tools";
        license = lib.licenses.mit;
        mainProgram = "rea";
        platforms = ["x86_64-linux" "aarch64-linux"];
      };
    });
  };
  module = _: {
    home = {
      lib,
      packages,
      ...
    }: let
      skill = "${packages.default}/lib/rea-agents/skills/reverse-engineer-anything";
    in {
      home.packages = [packages.default];
      programs.mcp = {
        enable = true;
        servers.rea = {
          command = lib.getExe packages.default;
          args = ["mcp"];
          enabled = false;
        };
      };
      programs.claude-code.skills.reverse-engineer-anything = skill;
      programs.opencode.skills.reverse-engineer-anything = skill;
    };
  };
  docs = ''
    Hosts with both the `agents` and `reverse-engineering` IDs get REA (Reverse Engineer
    Anything, <https://rea.tools>): the `rea` CLI, its `reverse-engineer-anything` skill for
    Claude Code and OpenCode, and an optional MCP server named `rea`. The server is declared
    with `enabled = false`, so no agent loads it by default; start a session with
    `claude --mcp rea`, `opencode2 --mcp rea`, or `fx --mcp rea` to use it. The skill falls
    back to the CLI, for example `rea analyze-javascript-application PATH --json`, when the server is not loaded.

    The package is the published npm tarball with its bundled dependencies. Native analysis
    uses Ghidra from Nixpkgs: the wrapper sets `GHIDRA_INSTALL_DIR` and `JAVA_HOME` (JDK 25)
    unless they are already set. Do not run `rea setup`, `rea update` or `rea uninstall`;
    they edit agent configuration that this module manages. `rea doctor` is read-only.
  '';
}
