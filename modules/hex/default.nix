# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "hex";
  ids = ["hex"];
  state = {
    home.directories = [
      # Models, settings, history, and the GNOME remote desktop grant.
      ".local/share/hex"
      # Personal transforms.
      ".config/hex"
    ];
  };
  module = _: {
    home = {
      inputs,
      packages,
      ...
    }: {
      imports = [inputs.hex.homeManagerModules.hex];
      programs.hex = {
        enable = true;
        autostart = true;
        package = packages.default;
      };
    };
  };
  packages = {
    inputs,
    system,
    ...
  }: {default = inputs.hex.packages.${system}.default;};
  docs = ''
    Installs Hex, a local voice dictation app, and starts it with the graphical session.
    Hold Ctrl+Alt+Space to dictate. The package comes from the `hex` flake input and updates
    with `flake.lock`.
  '';
  imperativeSteps = ''
    1. Open Hex and download a speech model.
    2. Approve the global shortcuts when GNOME asks.
    3. Allow remote control at the first paste, which Hex uses to insert text.
  '';
}
