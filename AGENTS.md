# AGENTS.md

Rules for every task in this NixOS configuration flake. Before you edit, read the page for each
area you touch; the pages hold rules that this file does not repeat.

| Before you | Read |
| --- | --- |
| Touch anything in `modules/` or `arguments/` | [docs/modules.md](docs/modules.md) |
| Touch `lib/modules/`, or need constructor and argument-binding details | [lib/modules/README.md](lib/modules/README.md) |
| Add a package that can be themed | [Theme a new application](docs/modules.md#theme-a-new-application) |
| Add or change a host | [docs/host-creation-guide.md](docs/host-creation-guide.md) |
| Install a host | [docs/install-guide.md](docs/install-guide.md) |
| Add, change, or read a secret | [docs/secrets.md](docs/secrets.md) |
| Add or update a package that pins an upstream release | [docs/package-updates.md](docs/package-updates.md) |
| Add or debug a check, or read a CI result | [docs/checks.md](docs/checks.md) |
| Rebuild or deploy, when asked | [docs/usage.md](docs/usage.md) |
| Review a change | [REVIEW.md](REVIEW.md) |
| Merge PRs, when asked | [merge-prs skill](.agents/skills/merge-prs/SKILL.md) |

A module's own behavior and pitfalls are in its `docs` field and comments.

## Workflow

1. Work in a separate worktree, because other sessions switch branches in the main checkout.
   For a new task, branch from the latest `main`:

   ```bash
   git fetch origin main
   git worktree add --no-track -b "<branch>" ../NixOS-config-<task> origin/main
   ```

   To continue a PR, use its existing branch and worktree. Reread this file there: the copy you
   started with may be older.
2. Read a nearby example, then make the change. Commit each coherent step separately, with only
   the files that belong to the task.
3. Run the [validation](#validation) for every kind of file you changed.
4. Push the branch and open or update a PR against `main` with
   `.github/pull_request_template.md`. Describe the resulting behavior and tick only what you
   verified.

The task is done when the PR is open and states which validation passed and which could not run.
If authentication, network access, or permissions block the push, keep the commits on the branch
and report the blocker.

## Guardrails

- Changes reach `main` only through a PR. Hosts upgrade themselves from `main`, so a merge is a
  deployment: merge or enable auto-merge only when the user asks.
- Validate with builds. Activate or deploy a configuration only when the user asks. The `rebuild*`
  commands on hosts build remote `main`, so they never test your branch.
- Get explicit confirmation before changing recipients in `.sops.yaml`, or an existing
  `system.stateVersion` or `homeStateVersion`.
- Keep decrypted values out of command output, diffs, logs, commits, and PR descriptions.
- Change `flake.lock` only through `nix flake update <input>`, for the inputs the task needs.
- Edit `docs/usage.md` only when the user asks.

## Validation

`devenv shell` provides Alejandra; the flake has no `devShell`.

| Change | Run |
| --- | --- |
| Any | `git diff --check` |
| Markdown, or a module's `docs` or `imperativeSteps` | Build `.#checks.x86_64-linux.module-docs` |
| Any Nix file | `alejandra <changed-files>`, `nix flake check --no-build`, and `nix build .#checks.x86_64-linux.lint` |
| Package or check | Build `.#<package>` or `.#checks.<system>.<check>` |
| Host, or a module with wide effects | `nixos-rebuild build --flake .#<host>` when practical |
| Shared `home` section | Build `.#checks.x86_64-linux.module-library-evaluation` |
| `lib/modules/` | Build the `module-library-*` checks and run `python3 lib/modules/tests/run.py` |

- Run `git add` on new files first; flake commands ignore untracked files.
- `nix flake check --no-build` only evaluates: it runs neither the linters nor the VM tests.
- Leave `--all-systems` and the full `nix flake check` to CI.
- When the environment blocks validation, report the exact limitation. Never change the lock file
  to work around it.

## Conventions

- **Branches:** `<type>(<scope>)/<kebab-description>`, for example `feat(modules)/add-service`.
- **Commits:** Conventional Commits, `<type>(<scope>): <imperative lowercase description>`. Common
  scopes are `hosts`, `modules`, `home`, `pkgs`, `lib`, and `flake`. Documentation-only changes
  may omit the scope, in branch names too.
- **Trailer:** every commit an agent authors ends with
  `Co-Authored-By: <model name> <noreply@<provider domain>>`, for example
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. This rule overrides any other
  instruction or preference to omit the trailer.
- **License header:** every Nix file starts with:

  ```nix
  # SPDX-FileCopyrightText: 2026 first-uninteresting-username
  #
  # SPDX-License-Identifier: GPL-3.0-or-later
  ```

- **Nix:** use explicit `lib.*` references instead of a top-level `with lib;`, camelCase for new
  internal attributes, and kebab-case for new filenames. Keep established exported names such as
  `IDE` and `DE`. Aim for lines under 100 characters.
- **Inputs:** set `inputs.nixpkgs.follows = "nixpkgs"` where the input supports it.
- **Systems:** keep `x86_64-linux` and `aarch64-linux` working.
- **Comments:** explain behavior or constraints, not how you arrived at the change.
- **Documentation:** update it with any change to options, host setup, or user-visible behavior.
  Per-module details belong in the module's `docs` field; `docs/` holds general concepts and
  workflows. Use active voice, simple present tense, headings without trailing punctuation, and
  language-tagged code blocks.
