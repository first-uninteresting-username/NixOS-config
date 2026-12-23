# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "niks3-cache";
  ids = ["nix" "secrets"];
  module = {
    niks3CacheHost ? "niks3.iameasytoremember.com",
  }: {
    nixos = {
      config,
      lib,
      secretsEnable,
      ...
    }: {
      config = lib.optionalAttrs secretsEnable {
        sops = {
          secrets."NIKS3_READER_TOKEN" = {};
          # Only root reads the file: the Nix daemon does the downloads.
          templates."nix-netrc".content = ''
            machine ${niks3CacheHost}
            login nix
            password ${config.sops.placeholder."NIKS3_READER_TOKEN"}
          '';
        };

        nix.settings = {
          netrc-file = config.sops.templates."nix-netrc".path;
          # Downloads use the home connection, so every public cache takes precedence.
          substituters = ["https://${niks3CacheHost}?priority=50"];
          trusted-public-keys = [
            "niks3.iameasytoremember.com-1:VpZifBpIcPaKjHVdrMFhsLBMzCxxmWvcmjF3QaSd9pY="
          ];
        };
      };
    };
  };
  docs = ''
    Hosts with the `nix` and `secrets` IDs and `secretsEnable = true` download from the private
    [niks3](https://github.com/Mic92/niks3) binary cache at `niks3CacheHost`. It runs on the
    Orchard server next to the public Cachix cache, and CI pushes to both.

    The cache rejects anonymous downloads. Sops-nix writes the read-only `NIKS3_READER_TOKEN`
    to a netrc file that only root can read, and the Nix daemon sends it. The token cannot
    push or delete.

    The cache has the lowest priority, so Nix uses it only for paths that no public cache has.
    When the server is down, Nix prints a warning and uses the other caches.
  '';
}
