# Secrets

Secrets live encrypted in `secrets/secrets.yaml`. Sops-nix decrypts them on each host with that
host's age identity. `.sops.yaml` lists the recipients; changing them requires explicit
confirmation from the maintainer.

## Edit secrets

`set-secret` stores one value. Run it inside a checkout of the repository. It prompts for the
value without showing it, so the value stays out of shell history and process listings:

```bash
set-secret EXAMPLE_API_KEY
```

A slash separates nested keys. To store a file such as a private key, pass `--file`. The command
also reads a value from standard input:

```bash
set-secret --file ./key.pem syncthing/keys/<host>
mkpasswd -m yescrypt | set-secret sudo_password/<host>
```

Hosts with `secretsEnable = true` install the command. Before a host has it, run
`nix run .#secrets-set-secret -- <name>` from the checkout.

Only root can read the age identity on installed hosts. `sops-easy` runs sops with that identity,
so run it through `run0` to edit the whole file. Return the file to your user afterwards:

```bash
run0 sops-easy secrets/secrets.yaml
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
