# Create a host

A new host needs a declaration, a hardware module, and, with secrets enabled, its credentials.
[Install it](install-guide.md) after the change reaches `main`.

## Choose a host name and architecture

Use the [host names](host-names.md) guide for naming. The current desktop configurations
use UEFI and x86_64-linux. The flake also supports aarch64-linux package and check outputs.

## Create a host declaration

Copy `hosts/_template.nix` to `hosts/<name>.nix`, or use an existing host declaration as
the starting point for similar hardware. Set `name`, `role`, `system`, `ids`, and `args`.
The registry derives `hostName` from `name`; do not add it to `args`. Discovery passes
each declaration to the registry's `mkHost` constructor automatically. Do not import
repository declarations or call `mkHost` manually in a host file.

A host selects a module when it contains every module ID. Related IDs are explicit:
selecting a desktop module does not automatically select its theme or Wayland configuration.
See [modules](modules.md) and the [common argument reference](module-reference.md).

## Add host-specific configuration

Copy `modules/_template/` to `modules/host-<name>/`. Change the declaration's `name` and
ID to `host-<name>`, then include that ID in the host declaration. This template is a
host-specific module fragment, not a bootable host. The host declaration selects it
alongside the common modules needed by the machine. Put hardware settings,
state versions, disk setup, and upstream hardware imports in its `nixos` section.
The host declaration itself has no inline configuration or module-import field.

Place companion files such as `disko.nix` and `facter.json` under an underscore-prefixed
`_sources/` directory. Import the disko module and source explicitly from the host module.
Generate a hardware report on the intended host:

```bash
# On an installation ISO. On an installed host, use run0 instead of sudo.
sudo nix run --option experimental-features "nix-command flakes" nixpkgs#nixos-facter -- -o facter.json
```

Use `modules/host-armin/` or `modules/host-victim/` as a desktop example.
Match `homeStateVersion` to the intended Home Manager compatibility version and set
`system.stateVersion` deliberately for a new installation. Preserve both on existing hosts.

## Configure users and secrets

Set `userName` and enable user creation with `userEnable`. Desktop declarations select
`desktop-password`, `secrets`, and `ssh`, which resolve encrypted credentials for the
derived host name when `secretsEnable = true`. This argument defaults to false.
Select the ordinary `git`, `ssh`, and `networking-desktop` modules on hosts without
managed secrets too; separate secretless variants are no longer needed. Without managed
secrets, Git uses a local identity, SSH uses keys supplied by the user, and NetworkManager
accepts manually configured connections. ISO hosts keep their public user credentials.
Set `preservationEnable` only with a suitable `/persist` filesystem.

[Store encrypted secrets](secrets.md) with `set-secret`. List the entries that the host's modules
read, then add the missing ones to `secrets/secrets.yaml`:

```bash
nix eval --json .#nixosConfigurations.<name>.config.sops.secrets --apply builtins.attrNames
```

Entries ending in the host name are specific to it, such as `sudo_password/<name>`,
`ssh_keys/private/<name>`, and `host_keys/private/<name>`. The imperative steps of each module
explain how to create its entries. Build and open them before the installation:

```bash
nix build .#nixosConfigurations.<name>.documentation.package
./result/bin/open-docs
```

The host decrypts secrets with its own age identity. Create one outside the repository, and keep
the file for the installation:

```bash
nix shell nixpkgs#age -c age-keygen -pq -o keys.txt
```

Its public key must become a recipient in `.sops.yaml`, followed by `sops updatekeys`. Changing
recipients requires explicit confirmation from the maintainer; never commit private identities
or plaintext secrets.

## Validate the configuration

```bash
alejandra hosts/<name>.nix modules/host-<name>/
nix flake check --no-build
nixos-rebuild build --flake .#<name>
```

Build validation does not activate the configuration. Review the resulting settings before
installing or deploying. The [checks guide](checks.md#validate-locally) covers VM checks.
