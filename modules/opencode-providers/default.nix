# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}: let
  providerDir = ./_providers;
  # Each _providers/<id>.json holds an OpenCode `providers.<id>` entry. The extra
  # `apiKeySecret` field names the sops secret that holds the provider's API key, and the
  # extra `modelFilter` field is a regex the sync tool applies to model IDs.
  providers = builtins.listToAttrs (map (file: {
      name = builtins.replaceStrings [".json"] [""] file;
      value = builtins.fromJSON (builtins.readFile (providerDir + "/${file}"));
    }) (builtins.filter (f: builtins.match ".*\\.json" f != null)
      # Git does not track empty directories, so the directory may be absent.
      (builtins.attrNames (
        if builtins.pathExists providerDir
        then builtins.readDir providerDir
        else {}
      ))));
  withSecret = provider: provider ? apiKeySecret;
in
  mkModule {
    name = "opencode-providers";
    ids = ["agents"];
    module = {
      opencodeProviderSecretDir ? "/run/secrets/opencode-providers",
    }: let
      secretPath = provider: "${opencodeProviderSecretDir}/${provider.apiKeySecret}";
    in {
      nixos = {
        lib,
        secretsEnable,
        userName,
        ...
      }: {
        config = lib.optionalAttrs secretsEnable {
          sops.secrets =
            lib.mapAttrs' (_: provider:
              lib.nameValuePair provider.apiKeySecret {
                path = secretPath provider;
                owner = userName;
              })
            (lib.filterAttrs (_: withSecret) providers);
        };
      };
      home = {
        lib,
        secretsEnable,
        ...
      }: {
        # OpenCode substitutes the {file:} reference at startup, so keys stay out of the store.
        programs.opencode.settings.providers =
          lib.mapAttrs (_: provider:
            lib.recursiveUpdate (removeAttrs provider ["apiKeySecret" "modelFilter" "modelProbe"])
            (lib.optionalAttrs (secretsEnable && withSecret provider) {
              settings.apiKey = "{file:${secretPath provider}}";
            }))
          providers;
      };
    };
    packages = {pkgs, ...}: {
      # Refreshes a provider file's model list from its OpenAI-compatible /models endpoint.
      # Existing per-model settings are kept; models the endpoint no longer lists, or that do
      # not match the file's optional `modelFilter` regex, are removed. With `modelProbe`, models
      # the key cannot call are removed too.
      sync-models = pkgs.writeShellApplication {
        name = "opencode-provider-sync-models";
        runtimeInputs = [pkgs.curl pkgs.jq];
        text = ''
          if [ $# -ne 1 ]; then
            echo "usage: opencode-provider-sync-models <provider.json>" >&2
            exit 2
          fi
          file=$1
          baseUrl=$(jq -er '.settings.baseURL' "$file")
          secret=$(jq -r '.apiKeySecret // empty' "$file")
          auth=()
          if [ -n "$secret" ]; then
            keyFile=''${OPENCODE_PROVIDER_SECRET_DIR:-/run/secrets/opencode-providers}/$secret
            auth=(-H "Authorization: Bearer $(cat "$keyFile")")
          fi
          filter=$(jq -r '.modelFilter // ""' "$file")
          ids=$(curl -fsS "''${auth[@]}" "''${baseUrl%/}/models" \
            | jq --arg re "$filter" '[.data[].id | select(test($re))]')
          if [ "$(jq -r '.modelProbe // false' "$file")" = true ]; then
            # Keep only models the key can call. 429 responses are retried; 401, 402, 403
            # and 404 drop the model; any other failure aborts so a flaky run removes nothing.
            body=$(mktemp)
            usable=()
            for id in $(jq -r '.[]' <<<"$ids"); do
              for attempt in 1 2 3 4 5 6; do
                status=$(curl -sS -o "$body" -w '%{http_code}' "''${auth[@]}" \
                  -H 'Content-Type: application/json' \
                  -d "$(jq -cn --arg m "$id" \
                    '{model: $m, max_tokens: 16, messages: [{role: "user", content: "hi"}]}')" \
                  "''${baseUrl%/}/chat/completions")
                [ "$status" = 429 ] || break
                echo "rate limited probing $id (attempt $attempt), waiting" >&2
                sleep 15
              done
              case $status in
                2??) usable+=("$id") ;;
                401 | 402 | 403 | 404) echo "skipping $id: HTTP $status" >&2 ;;
                *)
                  echo "probing $id failed: HTTP $status" >&2
                  cat "$body" >&2
                  exit 1
                  ;;
              esac
            done
            rm "$body"
            ids=$(jq -n '$ARGS.positional' --args "''${usable[@]}")
          fi
          tmp=$(mktemp)
          jq --argjson ids "$ids" '
            . as $p | .models = ([$ids[] | {key: ., value: ($p.models[.] // {})}] | sort_by(.key) | from_entries)
          ' "$file" > "$tmp"
          mv "$tmp" "$file"
          jq -r '"\(.models | length) models in \(input_filename)"' "$file"
        '';
      };
    };
    docs = ''
      The `agents` host ID enables this module. It adds an OpenCode provider for every
      `_providers/<id>.json` file in the module directory, using the file name as the
      provider ID. Each file is an OpenCode `providers.<id>` entry, with `name`, `package`,
      `settings.baseURL`, and a declared `models` list.

      The optional `apiKeySecret` field names a sops secret. With secrets enabled, sops-nix
      decrypts it to `opencodeProviderSecretDir/<secret>`, and OpenCode reads it through a
      `{file:}` reference in `settings.apiKey`. The key stays out of the Nix store.

      The optional `modelFilter` field is a regular expression (jq `test` syntax). The sync
      tool keeps only model IDs that match it; for example, `":free$"` keeps only free models.
      OpenCode never sees this field.

      The optional `modelProbe` field, when `true`, makes the sync tool send each listed model
      a minimal chat completion and keep only the models that answer. Use it when `/models`
      lists models the key cannot call, such as paid models on a free-tier key. Each probe
      spends a few tokens. OpenCode never sees this field.

      A model entry can set `limit.context` and `limit.output`. Set `limit.output` when the
      provider caps output tokens below OpenCode's default; otherwise every request fails.
    '';
    imperativeSteps = {lib}: ''
      ### Store the provider keys

      The declared providers read these secrets. Store each with `set-secret <name>`:

      ${lib.concatStringsSep "\n" (lib.mapAttrsToList (id: provider: "- `${provider.apiKeySecret}` for `${id}`")
          (lib.filterAttrs (_: withSecret) providers))}

      ### Add a provider

      These steps work for any OpenAI-compatible endpoint. Run them in Bash from the
      repository root.

      1. Create `modules/opencode-providers/_providers/<id>.json`. The file name becomes the
          provider ID in OpenCode, and `apiKeySecret` names the sops secret for the key:

          ```json
          {
            "name": "Example",
            "package": "@ai-sdk/openai-compatible",
            "apiKeySecret": "EXAMPLE_API_KEY",
            "settings": {"baseURL": "https://api.example.com/v1"},
            "models": {}
          }
          ```

      2. Store the key in sops. The command prompts for the key, so it stays out of shell
          history and process listings:

          ```bash
          set-secret EXAMPLE_API_KEY
          ```

      3. Fill `models` from the provider's `/models` endpoint. Before the first rebuild the
          key is not yet in `/run/secrets`, so point the sync tool at a temporary copy:

          ```bash
          d=$(mktemp -d) && read -rsp 'API key: ' key && printf %s "$key" > "$d/EXAMPLE_API_KEY"
          OPENCODE_PROVIDER_SECRET_DIR=$d nix run .#opencode-providers-sync-models -- \
            modules/opencode-providers/_providers/<id>.json
          rm -r "$d"
          ```

      4. Merge the JSON file and `secrets/secrets.yaml` to `main`, then rebuild. The models appear in
          OpenCode's model picker as `<id>/<model>`.

      ### Maintain a provider

      Refresh the model list after the rebuild with the command below, then commit the changed
      file. It keeps per-model settings such as `limit` and removes models the endpoint no
      longer lists:

      ```bash
      nix run .#opencode-providers-sync-models -- modules/opencode-providers/_providers/<id>.json
      ```

      To rotate a key, repeat step 2. To remove a provider, delete its JSON file and run
      `run0 sops-easy unset secrets/secrets.yaml '["EXAMPLE_API_KEY"]'`.
    '';
  }
