# Secrets

Secrets live encrypted in `secrets/secrets.yaml`. Sops-nix decrypts them on each host with that
host's age identity. `.sops.yaml` lists the recipients; changing them requires explicit
confirmation from the maintainer.

## Edit secrets

On installed hosts, only root can read the age identity. `sops-easy` runs sops with that identity,
so run it through `run0` from the repository root. Return the file to your user afterwards:

```bash
run0 sops-easy secrets/secrets.yaml
run0 chown "$USER": secrets/secrets.yaml
```

To set one entry without opening an editor, pass its value as a JSON string on standard input.
The value then stays out of shell history and process listings. Run this in Bash, because Fish's
`read` takes other flags:

```bash
read -rsp 'Value: ' value
printf %s "$value" | jq -Rs . \
  | run0 sops-easy set --value-stdin secrets/secrets.yaml '["EXAMPLE_API_KEY"]'
run0 chown "$USER": secrets/secrets.yaml
```

To remove an entry, use `run0 sops-easy unset secrets/secrets.yaml '["EXAMPLE_API_KEY"]'`.

Sops-nix checks at build time that every declared secret exists. Add the entry before you build a
host that uses it, and commit both changes together.

## Handle values safely

- Never commit plaintext secrets or private keys, and never print decrypted values.
- Modules read secrets at run time from their sops paths. Values interpolated into Nix code or
  module documentation end up in the world-readable Nix store.
- Desktop passwords are yescrypt hashes from `mkpasswd -m yescrypt`.
- ISO images and test fixtures use intentionally public credentials. Never reuse them on a
  desktop, or desktop credentials in a fixture.
