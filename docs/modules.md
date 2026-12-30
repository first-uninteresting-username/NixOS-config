# Modules

The modules-v3 registry discovers declarations under `modules/`, host selections under
`hosts/`, and common arguments under `arguments/`. Each module owns its configuration,
packages, checks, documentation, and companion sources. See the
[library API][module-api].

## Select modules

Hosts declare `name`, `role` (`nixos` or `home`), `system`, `ids`, and `args`.
A module is selected when the host contains every one of its IDs. Empty IDs match all
hosts. IDs do not add dependencies automatically, so a host that selects `GNOME` also lists
related IDs such as `wayland`, `theme`, and `home-manager`. A module's `docs` field names
companion IDs where they matter.

Find the hosts and modules that use an ID:

```bash
git grep -n '"<id>"' -- hosts modules
```

IDs need no matching empty module declaration. A module exists only when it contributes
configuration, state, packages, checks, assertions, or documentation.

`hostName` is derived from `name`. The generated NixOS modules embed the user's home
configuration, while standalone Home Manager ignores NixOS-only sections.

## Declare configuration

```nix
{mkModule, ...}:
mkModule {
  name = "example";
  ids = ["example"];
  module = _: {
    nixos = {packages, ...}: {
      environment.systemPackages = [packages.default];
    };
    home = {config, ...}: {
      home.sessionVariables.EXAMPLE_HOME = config.home.homeDirectory;
    };
  };
  packages = {pkgs, ...}: {
    default = pkgs.writeShellScriptBin "example" "echo example";
  };
}
```

Request values explicitly in function parameters. Common arguments have types,
descriptions, and optional defaults in `arguments/`; the [argument reference](module-reference.md)
is generated from those declarations. Module-specific defaults use ordinary optional
function parameters. Explicit host values override function defaults and common defaults.
Put system-only requirements in the `nixos` function and home-only requirements in `home`.
Share settings between modules through these arguments, not through `custom.*` options.

Standalone Home Manager evaluates `home` sections without a NixOS configuration, so a shared
`home` section must not require `osConfig`. Use a declared argument instead.

Each module has its own directory. Place companion Nix sources in underscore-prefixed
files or directories so discovery excludes them. Modules do not import other registry
modules or consume another module's package exports.

## Declare tools for agents

Coding agents learn about tools from two shared Home Manager options. Declare MCP servers in
`programs.mcp.servers` and command-line tools in `programs.agentClis`:

```nix
programs.agentClis.example = {
  package = pkgs.example;
  description = "What the CLI does and when an agent should use it.";
  instructions = "Markdown with defaults, examples, and pitfalls.";
};
```

Every agent session lists the command with its description; agents load the instructions when
they use the CLI. The `agent-clis` module documents the fields.

## Theme a new application

Nothing themes applications automatically. Before you add a package with an interface or colored
output, check whether someone already maintains a theme for it:

1. [Stylix modules](https://github.com/nix-community/stylix/tree/master/modules) map a base16
   palette to application settings. Copy the mapping, not the dependency, and credit Stylix as the
   existing copies do.
2. [Tinted Theming](https://github.com/tinted-theming/home#template-repositories) lists base16
   template repositories. Add the repository as a `flake = false` input and fill its template with
   `config.lib.theme.render`.

If neither has one, use the terminal's 16 colors or the application's own dark theme, or write a
small mapping. Put the theme in the module that installs the application, and keep it working
without a theme:

```nix
home = {config, lib, ...}: {
  programs.example = lib.mkIf (config.lib ? theme) {
    settings.background = config.lib.theme.css.base00;
  };
};
```

Take every color from the palette, so that a different `theme.base16Scheme` changes all
applications. The `theme` module documents the available attributes.

## Declare state

Declare the paths a module needs across reboots in its `state` field, not in
`preservation` options:

```nix
mkModule {
  name = "example";
  ids = ["example"];
  state = {
    nixos.directories = ["/var/lib/example"];
    home = {config}: {
      directories = [".local/share/example" config.programs.firefox.configPath];
      files = [".config/example/settings.json"];
    };
  };
}
```

System paths are absolute. Home paths are relative to the user's home directory, and a
`home` function receives the Home Manager `config`. Entries can also be attribute sets in
the preservation format, such as `{directory = ".ssh"; mode = "0700";}`. Use functions with
`lib.optional` for conditional state, for example on `secretsEnable`.

The `preservation` module keeps the collected state under `/persist` when
`preservationEnable` is true. Modules therefore need neither `preservationEnable` nor
`userName` for persistence. Each host's documentation lists its declared state.

## Packages and checks

A module's `default` package exports under its module name. Other packages export as
`<module>-<package>`; checks follow the same rule. Exports exist independently of host
selection. Installing a package requires an explicit system or home setting.

For example, the `orchard-cli` module exports `orchard-cli`, and the `update` module's `rebuild`
package exports as `update-rebuild`. Inside its own module, a section reaches the package through
the requested `packages` argument, as in the example above. ISO packages are `host-john` and `host-wall-e`; their checks remain `iso-john` and
`iso-wall-e` in the separate ISO tier.

Packages that pin an upstream release declare `passthru.updateScript` with
`pkgs.nix-update-script`. Run `nix run .#update-packages` to update them; see
[package updates](package-updates.md).

Checks use independent fixtures with explicit argument values. Existing VM checks live in
module-local `_checks/` directories, and KVM checks run only on x86_64-linux.
CI selects affected checks and packages from generated ownership metadata at the merge
base and head revisions: a change inside a module directory triggers that module's targets. The
[checks guide](checks.md) describes selection, validation, and the separate ISO tier.

## Read host documentation

Every host automatically installs its own documentation. Run `open-docs` to browse the
Markdown pages in the terminal, or `open-docs <page>` to open one. The host documentation entry
in the application menu opens the same pages as HTML in a graphical browser. Both entry points work with local files and do not require a server.

The site includes pages for selected modules supplying `docs` or `imperativeSteps`, a
combined imperative-steps page sorted by module name, a State page listing declared state
by module, and the common-argument reference.
Opening a page does not execute its instructions. Selected modules without content do
not produce empty pages.

Module declarations can supply plain Markdown or functions requesting host arguments:

```nix
docs = {hostName}: "Configuration for `${hostName}`.";
imperativeSteps = {role, userName}:
  if role == "home" then "Prepare the home directory for `${userName}`." else null;
```

Every sops secret that a host declares needs an imperative step that names it, normally with
`set-secret <name>`. Write `<host>` for the host name in a per-host entry. Indent code blocks
inside numbered lists to match the item text, or the numbering restarts. The `module-docs` check enforces
these rules and rejects broken links.

Use `role` guards for instructions that only apply to one host role. Only arguments used
by the resulting text are evaluated. Never embed secret values in generated documentation.
The [library API][host-documentation] describes the available context.

Build the documentation without building or activating the system:

```bash
nix build .#nixosConfigurations.armin.documentation.package
./result/bin/open-docs
```

## Regenerate the argument reference

```bash
nix run .#module-docs-update
```

The command writes `docs/module-reference.md`, which the documentation site generates when it
builds. Change the declarations in `arguments/` instead of the generated file.

[module-api]: https://github.com/first-uninteresting-username/NixOS-config/blob/main/lib/modules/README.md
[host-documentation]: https://github.com/first-uninteresting-username/NixOS-config/blob/main/lib/modules/README.md#host-documentation
