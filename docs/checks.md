# Checks and CI

Behavioral checks target failures that evaluation and package builds cannot detect. Use a
check when an integration is likely to break, or when a regression escaped earlier validation. Test
observable behavior through the repository's real modules and disposable fixtures. Avoid
repeating upstream tests or asserting only that an option has its assigned value.

Behavioral checks and packages belong to their declaring modules. CI uses generated ownership
metadata at the merge base and head revisions to select affected outputs on each supported system.

The `lint` check (`modules/lint/`) runs Alejandra, Deadnix, and Statix over the repository
source. Templates under `modules/_template/` and `hosts/_template.nix`, plus intentionally
excluded discovery fixtures, are excluded there, in one list. Stylix
configures appearance; it does not format source examples. VM fixtures compose exported
modules directly through `runNixOSTest` so they can inject fault conditions and test-only
hardware without adding production host declarations.

The `secrets-toggle` evaluation check composes all credential consumers with secrets
both enabled and disabled, including a disabled fixture without sops imported and a
standalone Home Manager fixture. It catches accidental sops dependencies and shell startup
scripts that still read managed tokens when secrets are disabled. It does not decrypt
production secrets or execute VM tests.

The `module-docs` check renders the documentation of every host. It fails when a declared secret
has no imperative step, a numbered list restarts, a command runs `sops-easy` without root, or a
local link in host documentation or the repository's Markdown files is broken. Like `lint`, it
runs on every PR, because any module can break it. It does not fetch external links.

## CI tiers

| Tier | Trigger | Work |
| --- | --- | --- |
| Basic validation | Every PR, pushes to main, and full runs | Reuse **Flake check** to build the `lint` and `module-docs` checks, run the module-library diagnostics and branch-policy tests, and evaluate `nix flake check --no-build --all-systems`. |
| Non-ISO packages | Affected module directories in a PR; all on full runs | Build selected exported packages on their supported systems. Shared infrastructure changes select all non-ISO packages. |
| Behavioral tests | Affected files in a PR; complete suite on full runs | Build selected runtime and module-library checks. Any `flake.lock` change selects the complete non-ISO suite. |
| Installed hosts | `flake.lock` changes in a PR; full runs | Build armin, victim, and nisha. Hosts upgrade from main and lock updates merge automatically, so the builds gate the merge. |
| ISO images and smoke tests | **ISO build** on demand | Build john, wall-e, or both at a selected ref and boot the actual exported images. |
| Weekly master check | Thursday at 08:00 UTC on main | Basic validation, all non-ISO packages, the complete test suite, all five hosts, both ISO images, and both ISO smoke tests. |

**Flake build** also supports a manual full run on its selected workflow ref. The exported
`githubActions` matrices come from `github-actions/default.nix`. ISO package identity is
explicit: only `packages.x86_64-linux.host-john` and `packages.x86_64-linux.host-wall-e` move to the
ISO tier. Other package names and systems remain in the ordinary package matrix. Host
discovery keeps armin, victim, john, and wall-e apart even though they share a system.

Builds use `nix-fast-build --skip-cached`. Every selected package stays in its matrix;
a cached output can finish without rebuilding, while an uncached output must build. Cache publication is
optional and only enabled when the run has an authorized Cachix token. Fork PRs and runs
without cache write credentials still build using public substitutes.

Runs with cache write access also push newly built outputs and their closures to the private
niks3 cache at `niks3.iameasytoremember.com`, authenticated with the job's GitHub OIDC token.
This step cannot fail a build, and CI never downloads from niks3.

Basic validation checks formatting and lints without rewriting the PR. Statix's
`repeated_keys` style warning is disabled in `statix.toml` to allow the established
independent flake exports; other lint checks remain enabled. Host and module templates are
omitted from dead-code/lint validation where intentional placeholders require it. Start new
behavioral checks from a nearby module-owned `_checks/` fixture and declare them in that module.

## Ownership selection

`githubActions.selection` contains the per-system module ownership metadata and exported
package/check matrices. `.github/scripts/select-tests.py` validates their agreement in both
directions, including target names, systems, attributes, duplicate entries, and ISO tiers.
Missing, malformed, or inconsistent metadata fails discovery.

For PRs, discovery evaluates the merge base's snapshot from Git and the head snapshot from
the checked-out PR head. Builds use that same immutable head revision. The selector compares
the complete PR diff against the merge base; NUL-delimited paths and disabled rename detection
retain deleted files and both paths of renames. Selection uses ownership from both revisions,
follows moved modules to their current exports, and reports removed targets without trying
to build nonexistent outputs. A base predating the snapshot selects the complete non-ISO
suite so the initial migration remains covered. Evaluation errors never trigger that fallback.

A change anywhere inside a module directory selects every check and package declared in
that directory. Multiple declarations in one directory share its trigger. A module without
checks adds no behavioral tests merely because it changes; its exported packages still build.
Importing another module into a fixture does not make changes to that module select the
fixture's checks, so build such checks locally when you change the imported module.
See [Output ownership][output-ownership] for the declaration format.

Core infrastructure selects all non-ISO checks and packages: `flake.nix`, `flake.lock`, `lib/`,
`arguments/`, `github-actions/`, shared user/Home Manager composition, `.github/nix.conf`,
`.github/actions/`, the selection and aggregate scripts, and the flake-check, flake-build,
build-targets, and iso-build workflows. `CORE` in the selector is the authoritative list. Host declarations,
development tools, other workflows/scripts, documentation, and unknown Nix files do not fan out to
module checks. Add new shared infrastructure to the core list when introducing it.
Documentation-only changes outside module directories omit both build tiers. The workflow summary
lists targets, systems, reasons, and removed outputs. Base/head snapshots and selected/full-run
matrices remain workflow artifacts.

VM tests run on x86_64-linux. Module-library fixtures run on both supported systems.
The library evaluation check also evaluates the production GNOME/Fish
standalone Home Manager activation derivation without building its application
dependencies. Packages follow their per-system export availability.
The `iso-` checks and explicit ISO packages remain in the separate ISO tier, including after
lock-file changes. Scheduled/manual full runs still build every ordinary package and check,
all five hosts, both ISO images, and both smoke checks. An ordinary PR can explicitly omit
an empty package or check selection.

## Required status and logs

Keep **all-systems-passed** as the stable required branch-protection status. It requires
basic validation and discovery to succeed. Selected package and test tiers must succeed;
only an explicitly empty selection may produce a skipped package or test job. Host jobs must
succeed on full runs and when `flake.lock` changes, and ISO jobs on full runs; both must be
skipped otherwise. Missing, failed, cancelled,
pending, or unexpectedly skipped required tiers fail the aggregate.

Superseded PR runs are cancelled. Build and validation failures upload logs for 14 days;
GitHub also retains runner logs. Weekly failures create or update the `ci-failure` issue
with links to failed jobs. Test-selection matrices are retained as workflow artifacts.

## Scope of the suite

Checks cover repository-owned behavior. The suite does not test upstream service defaults,
GNOME sessions, Wi-Fi profiles, printing discovery, or host option
assignments. Linting, library diagnostics, branch-policy tests, and full flake evaluation run in
basic validation on every run. The diagnostics (`lib/modules/tests/run.py`) evaluate invalid
fixtures for both systems outside the sandbox, because a derivation cannot capture a Nix throw
message; the exports check does not repeat the evaluation assertions.

List every check with `nix eval --json .#checks.x86_64-linux --apply builtins.attrNames`; each
module's `_checks/` directory holds its fixtures. These checks cover shared behavior:

| Check | Observable contract |
| --- | --- |
| `update` | The production timer is enabled and targets the upgrade service. A delayed network target blocks rebuilding. The service calls `nixos-rebuild boot --refresh` for the correct flake/host, preserves failures, and recovers on a later run. The installed `rebuild` helper invokes `nh os boot --refresh` for that host and preserves failures. An accelerated timer triggers the real service. |
| `preservation-persistence` | A reboot with tmpfs root retains user/system state declared through `state`, user write access, machine ID, and an SSH host key while unpreserved control files disappear. |
| `iso-john`, `iso-wall-e` | The actual exported installation images boot, expose their configured SSH interface, activate Home Manager, and execute their configured Fish. John also contains the repository's gesture seed. These probes do not establish a working graphical session or installation. |
| `module-library-exports`, `module-library-evaluation` | Synthetic declarations exercise the custom registry's discovery, selection, argument binding, assertions, state collection, ownership, and exports. Production standalone homes are evaluated, not built. |

The persistence fixture checks this repository's selected paths and production integration.
At the pinned revisions, upstream preservation's [basic test][preservation-basic] covers generic
ownership, permissions, and symlinks, while its [first-boot test][preservation-firstboot] covers
machine-ID setup and persistence. This suite does not repeat that feature matrix. The ISO shell
probe loads this repository's generated Fish configuration, beyond upstream's
[generic shell tests][fish-tests].

Fixtures use disposable public credentials and local rebuild recorders. They never deploy a
system or use production credentials.

## Validate locally

Evaluate the flake on the local system, then build the affected behavioral test. CI evaluates
both systems:

```bash
nix flake check --no-build
nix build -L .#checks.x86_64-linux.update
```

Evaluation does not execute VM tests. ISO checks require KVM; the CI runner
makes `/dev/kvm` available to builders. Failed test scripts include service diagnostics or
serial logs. Use `--keep-failed` when investigating locally.

### Deliberate regressions

Some checks have a `-regression` companion that proves the check can fail. The companion
builds a deliberately broken variant of the same test through
`lib/checks/expect-regression.nix`, which wraps `pkgs.testers.testBuildFailure`. It passes only
when the broken test fails and its log contains the expected
`AssertionError: CHECKS_V2_REGRESSION:<marker>`, so evaluation, dependency, and VM startup
failures do not count as proof.

| Regression check | Intentional change and expected failure |
| --- | --- |
| `preservation-persistence-regression` | Removes preserved home directories; the user marker disappears after reboot. |
| `update-regression` | Mutates the actual upgrade script to swallow a failed rebuild; the service-failure assertion fails. |
| `wakatime-exclude-ai-sessions-regression` | Disables AI-session exclusion; AI heartbeats leak to the server. |

Regression checks are ordinary module checks, so CI selects and builds them like any other.
Build one locally with `nix build -L .#checks.x86_64-linux.update-regression`.

## Manual ISO builds

In GitHub Actions choose **ISO build**, select the workflow branch, choose `john`, `wall-e`,
or `both`, and optionally enter a branch, tag, or commit in `ref`. An empty `ref` uses the
selected workflow revision. Discovery resolves the ref to an immutable commit, and both
its ISO exports and matching actual-image smoke tests run at that commit.

The same operation is available through the CLI:

```bash
gh workflow run iso-build.yaml --ref main -f iso=both -f ref=main
```

Or build and boot-test an image locally:

```bash
nix build -L .#packages.x86_64-linux.host-wall-e
nix build -L .#checks.x86_64-linux.iso-wall-e
```

## Stale branch cleanup

**Clean stale branches** runs on the 9th of each month at 18:03 UTC and can also run
manually from the default branch. It deletes branches with no open PR and no commits
in the preceding calendar month. Closed and merged PRs do not prevent cleanup.
The default branch, `main`, protected branches, and open PR head or base branches
are preserved. The workflow rechecks PRs before deletion and uses a Git lease so a
concurrent push prevents deletion. Missing metadata or API errors stop deletion.
The cutoff uses commit timestamps, not the time an existing commit was pushed.
Deleted branch names appear in the workflow summary.

## Automatic dependency merging

**Update flake.lock** enables GitHub auto-merge, with a merge commit, on the PR it opens.
The PR changes only `flake.lock`, and the `main` ruleset requires `all-systems-passed`,
so GitHub merges it once **Flake build**, including the armin, victim, and nisha builds, succeeds. The workflow uses the `PAT` secret, so
the PR runs CI and the merge commit triggers push workflows. [Package updates](package-updates.md)
and every other PR still require a manual merge. Renovate merges its own container image
updates according to `renovate.json`.

[output-ownership]: https://github.com/first-uninteresting-username/NixOS-config/blob/main/lib/modules/README.md#output-ownership

[preservation-basic]: https://github.com/nix-community/preservation/blob/93416f4614ad2dfed5b0dcf12f27e57d27a5ab11/tests/basic.nix
[preservation-firstboot]: https://github.com/nix-community/preservation/blob/93416f4614ad2dfed5b0dcf12f27e57d27a5ab11/tests/firstboot.nix
[fish-tests]: https://github.com/NixOS/nixpkgs/blob/7fd4004d0511991fff3a0524856a9be09e28c5f0/nixos/tests/fish.nix
