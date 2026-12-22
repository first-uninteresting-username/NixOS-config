# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "playwright-mcp";
  ids = ["agents"];
  packages = {
    lib,
    pkgs,
    ...
  }: {
    # The Nixpkgs server run with Bun instead of Node.js, with the same environment as the
    # Nixpkgs wrapper, except that only Chromium is installed.
    default = let
      browsers = pkgs.playwright-driver.selectBrowsers {
        withFirefox = false;
        withWebkit = false;
      };
    in
      pkgs.runCommand "playwright-mcp-bun-${pkgs.playwright-mcp.version}" {
        nativeBuildInputs = [pkgs.makeWrapper];
        meta = {
          inherit (pkgs.playwright-mcp.meta) description homepage license;
          mainProgram = "playwright-mcp";
        };
      } ''
        # The wrappers in the Nixpkgs packages reference every browser, so copy only the libraries.
        mkdir $out
        cp -rL ${pkgs.playwright-mcp}/lib $out
        makeWrapper ${lib.getExe pkgs.bun} $out/bin/playwright-mcp \
          --add-flags $out/lib/node_modules/@playwright/mcp/cli.js \
          --set PLAYWRIGHT_BROWSERS_PATH ${browsers} \
          --set-default PLAYWRIGHT_MCP_BROWSER chromium \
          --run 'if [ -z "''${PLAYWRIGHT_MCP_USER_DATA_DIR-}" ]; then export PLAYWRIGHT_MCP_ISOLATED=1; fi'
      '';
  };
  module = {
    playwrightMcpArgs ? [],
  }: {
    home = {
      lib,
      packages,
      ...
    }: {
      programs.mcp = {
        enable = true;
        servers.playwright = {
          command = lib.getExe packages.default;
          args = playwrightMcpArgs;
        };
      };
    };
  };
  docs = ''
    The `agents` host ID enables this module. It adds the Playwright MCP server from Nixpkgs to
    the shared `programs.mcp.servers`, so Claude Code, OpenCode, and fx can drive a browser.
    The server runs with Bun instead of Node.js.
    It installs only Playwright's Chromium, so `--browser` cannot select Firefox or WebKit, and
    keeps the browser profile in memory.
    The browser window is visible by default. Pass server flags, such as `--headless`, through
    `playwrightMcpArgs`.
  '';
}
