# Review guidance

Review a change against the rules in [AGENTS.md](AGENTS.md) and the page it lists for each area
the change touches. Those pages are the standard; this file covers only what a reviewer does
beyond them.

## Gather evidence

Run the [validation](AGENTS.md#validation) for the changed files yourself, with
`alejandra --check` so the review does not rewrite them. Record what passed, failed, or could not
run. A failure caused by the network, Nix store, architecture, or missing KVM says nothing about
the behavior under test.

## Look beyond evaluation

Evaluation and linting already reject unknown arguments, duplicate names, failed assertions, and
bad formatting. Spend the review on what they miss:

- **Hosts:** hardware and disk sources match the intended host. Every related ID that the change
  relies on is listed in the host, and warnings about unused arguments are explained.
- **Services:** enable guards, firewall openings, startup ordering, and persistent state still
  hold. Consider boot, network, desktop, and update behavior where the change reaches them.
- **State:** each new path that must survive a reboot is declared in `state`.
- **Renames:** consumers of a renamed package, check, or module follow the new name.
- **Secrets:** the diff and logs contain no plaintext values, and hosts without managed secrets
  still work. Password secrets are available before users are created.
- **Checks:** a likely integration failure or a regression has a check that exercises the
  production module. A `-regression` companion fails on its intended assertion, not on a fetch or
  setup error.
- **CI selection:** new shared infrastructure is in the `CORE` list of
  `.github/scripts/select-tests.py`. `all-systems-passed` still fails on discovery errors and
  unexpected skips.
- **Workflows:** actions are pinned by SHA, and untrusted PR code gets no write credentials. Only
  the automatic merges described in [checks](docs/checks.md#automatic-dependency-merging) exist.
- **Host documentation:** it works without a web server and contains no secret values.
- **PR description:** its claims match the diff and the validation that ran.

## Report findings

Give each finding its own file, line, concrete failure scenario, and suggested correction.
Separate verified facts from assumptions, and order findings by severity:

- **Blockers:** evaluation failures, secret exposure, broken host behavior, and missing coverage
  for a regression that needs it.
- **Minor:** style, naming, and maintenance issues without a concrete failure.

Approve only after you reviewed every affected area. If evidence is missing, name the validation
that did not run and what could go wrong without it, so the maintainer can decide.
