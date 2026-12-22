# Rebuild and deploy

Every command on this page that applies a configuration uses remote `main`, except deploying
from a checkout. To validate a branch, build it instead; see [checks](checks.md#validate-locally).

## Rebuild the current host

Hosts that select the `update` module have these commands:

| Command | Effect |
| --- | --- |
| `rebuild` | Build `main` for this host and make it the default for the next boot. |
| `rebuild-switch` | Build `main` for this host and activate it immediately. |
| `rebuild-nisha` | Deploy `main` to nisha. |

These hosts also upgrade themselves: `nixos-upgrade.timer` runs `nixos-rebuild boot` on `main`
after boot and weekly, so a merged change becomes active after a later reboot.

## Deploy a remote host

[deploy-rs](https://github.com/serokell/deploy-rs) deploys the nodes in `deploy/default.nix`.
Each node has a `rebuild-<node>` app:

```bash
# Deploy main. `config` is a registry alias on hosts that select the nix module.
nix run config#rebuild-nisha
# Deploy the current checkout, for example to try a branch.
nix run .#rebuild-nisha
```

Extra arguments go to deploy-rs, for example `rebuild-nisha --dry-activate`.

nisha builds its own closure, because the x86_64 hosts cannot build aarch64-linux. deploy-rs asks
for the sudo password on nisha. If the new generation breaks SSH, deploy-rs rolls back.

## Read a host's documentation

`open-docs` shows the documentation of the modules that the host selects, including manual setup
steps. See [host documentation](modules.md#read-host-documentation).

## Use this flake elsewhere

Add the flake as an input, then import modules by name:

```nix
{
  inputs.nixos-config.url = "github:first-uninteresting-username/NixOS-config";

  outputs = {nixpkgs, nixos-config, ...}: {
    nixosConfigurations.example = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      specialArgs.userName = "alice";
      modules = [
        nixos-config.nixosModules.audio
        # Your hardware, users, and state versions.
      ];
    };
  };
}
```

- `nixosModules.<name>` integrates Home Manager and embeds the module's home section under
  `userName`. `homeModules.<name>` serves standalone Home Manager.
- Pass [common arguments](module-reference.md) and module arguments through `specialArgs`, or
  `extraSpecialArgs` for standalone Home Manager. The [library API][direct-consumers] describes
  precedence.
- Set the Home Manager `home.stateVersion` for that user yourself.
- Packages are available as `nixos-config.packages.<system>.<name>`.

If a module does not work outside this repository, open an
[issue](https://github.com/first-uninteresting-username/NixOS-config/issues).

[direct-consumers]: https://github.com/first-uninteresting-username/NixOS-config/blob/main/lib/modules/README.md#arguments-and-home-manager-integration
