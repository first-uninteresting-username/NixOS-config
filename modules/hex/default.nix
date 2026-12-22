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
        # Activation overwrites these; undeclared settings stay editable in the app.
        shortcut = "control+option+space";
        model = "parakeet_unified_en";
        language = "en";
        installModel = true;
        # Hex refuses to apply its own default cancel key, a bare Escape, so it stays undeclared.
        settings = {
          paste_last_hotkey = "control+option+v";
          "capture.hotkey" = "f9";
        };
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
    Hold Ctrl+Alt+Space to dictate, press Ctrl+Alt+V to paste the last dictation again, and
    press F9 to record the screen with Annotate. The package comes from the `hex` flake input
    and updates with `flake.lock`.

    The module declares the shortcuts, speech model, and language, and downloads the model at
    login when it is missing. Activation overwrites these if you change them in the app; other
    settings keep the values chosen there. `hex settings list` and `hex model list` show the
    names to declare.
  '';
  imperativeSteps = ''
    1. Approve the global shortcuts when GNOME asks.
    2. Allow remote control at the first paste, which Hex uses to insert text.
  '';
}
