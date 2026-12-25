# NixOS configuration

This repository manages five NixOS hosts through the modules-v3 registry: the desktops armin
and victim, the cloud desktop nisha, and the installation ISOs john and wall-e. Host IDs select
modules, and typed arguments supply shared configuration. Each module owns its system and home
configuration, packages, checks, and documentation.

Each page covers one job. Agents start with [AGENTS.md][agents], which holds the working rules
and routes tasks to these pages.

## Hosts

- [Create a host](host-creation-guide.md): declaration, hardware module, users, and secrets
- [Install a host](install-guide.md): seed the age identity and run nixos-anywhere
- [Rebuild and deploy](usage.md): apply `main`, deploy remotely, and use this flake elsewhere
- [Secrets](secrets.md): edit encrypted entries and handle values safely
- [Host names](host-names.md): origins and proposals
- [Keybinds](keybinds.md): GNOME, driftwm and XFCE shortcuts

## Modules

- [Write a module](modules.md): selection, sections, state, packages, and host documentation
- [Common arguments](module-reference.md): types and defaults, generated from `arguments/`
- [Update packages](package-updates.md): update scripts, pins, and scheduled updates
- [Checks and CI](checks.md): when to add a check, how CI selects it, and manual workflows
- [Configuration versions](versions.md)

[agents]: https://github.com/first-uninteresting-username/NixOS-config/blob/main/AGENTS.md
