# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "desktop-password";
  ids = ["desktop-password"];
  docs = ''
    Sets the user's login password from the yescrypt hash in the sops secret
    `sudo_password/<host>`. `sudo`, `run0`, and the login screen all ask for this password.
    Users are immutable, so `passwd` cannot change it.
  '';
  imperativeSteps = {secretsEnable}:
    if !secretsEnable
    then null
    else ''
      To set or change the login password, store its hash. `mkpasswd` prompts for the password:

      ```bash
      mkpasswd -m yescrypt | set-secret sudo_password/<host>
      ```

      Merge the change to `main`, then rebuild.
    '';
  module = _: {
    nixos = {
      config,
      lib,
      secretsEnable,
      hostName,
      userName,
      ...
    }:
      lib.optionalAttrs secretsEnable {
        sops.secrets."sudo_password/${hostName}".neededForUsers = true;
        users.users.${userName}.hashedPasswordFile = config.sops.secrets."sudo_password/${hostName}".path;
      };
  };
}
