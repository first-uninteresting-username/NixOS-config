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
      lib,
      packages,
      ...
    }: let
      skills = lib.genAttrs ["hex" "hex-annotate"] (name: "${inputs.hex}/skills/${name}");
    in {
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
          # The hex-annotate skill needs the commands that this enables.
          "labs.annotate_agent_tools" = true;
          "labs.gnome_clipboard_restore" = true;
          "labs.sound_alike_vocabulary" = true;
          "labs.tech_words" = true;
        };
      };

      programs.claude-code = {inherit skills;};
      programs.opencode = {inherit skills;};
      # fx reads user skills only from this directory; see the agent-clis module.
      home.file =
        lib.mapAttrs' (name: source:
          lib.nameValuePair ".agents/skills/${name}" {inherit source;})
        skills;

      # Approve the shortcuts above, so GNOME does not ask. GNOME skips its dialog when every ID
      # Hex requests is saved here. Hex puts the key in each ID, so change both together. GNOME
      # adds Hex to its shared `applications` list itself; declaring that would drop other apps.
      dconf.settings."org/gnome/settings-daemon/global-shortcuts/anomaly.hex".shortcuts = let
        inherit (lib.hm.gvariant) mkDictionaryEntry mkTuple mkVariant;
        approve = id: trigger: description:
          mkTuple [
            id
            [
              (mkDictionaryEntry ["shortcuts" (mkVariant [trigger])])
              (mkDictionaryEntry ["description" (mkVariant description)])
            ]
          ];
      in [
        (approve "dictation-CTRL-ALT-space" "<Control><Alt>space" "Dictation")
        (approve "paste-last-CTRL-ALT-v" "<Control><Alt>v" "Paste last dictation")
        (approve "capture-F9" "F9" "Annotate")
      ];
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

    The module declares the shortcuts, GNOME's approval of them, the speech model, and its
    language, and downloads the model at login when it is missing. Activation overwrites these if
    you change them in the app; other settings keep the values chosen there. `hex settings list`
    and `hex model list` show the names to declare.

    It also turns on Labs features that spell tech terms and vocabulary names correctly, restore
    the clipboard after a paste while XWayland runs, and let agents inspect Annotate captures.
    The vocabulary itself is not declared; add names with `hex vocabulary add`.

    Claude Code, OpenCode, and fx get the `hex` and `hex-annotate` skills from the same flake
    input, so the skills match the installed version. Do not use Hex's own skill installer. The
    skills let an agent read dictation history and captures, and what it reads goes to that
    agent's model provider.
  '';
  imperativeSteps = ''
    Allow remote control when GNOME asks at the first paste. Hex uses it to insert text.
  '';
}
