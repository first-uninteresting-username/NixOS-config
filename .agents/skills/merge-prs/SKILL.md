---
name: merge-prs
description: Merge open pull requests in this repository. Combines several PRs into one branch so the required CI check runs once, then merges with a merge commit. Use only when the user explicitly asks to merge PRs, land the PR queue, or merge specific PR numbers.
disable-model-invocation: true
---

# Merge pull requests

Land open pull requests into `main` with one CI run: combine two or more PRs into a single
branch, and merge a lone PR directly. Invoking this skill authorizes merging the
selected PRs; it does not authorize bypassing the ruleset, editing PR code, or resolving
conflicts.

With no further instructions, select every eligible open PR. Otherwise select only the PRs
the user names (numbers, branch names, labels, or a description).

## Repository constraints

- The `main-protection` ruleset allows only the **merge** method, and requires the
  `all-systems-passed` check (GitHub Actions). It accepts a check that ran on an older base, so
  GitHub does not catch PRs that pass alone and break together. This skill does: it merges a PR
  only after CI passed on top of current `main`. Merging PRs one by one therefore costs one CI
  run each, which is why several PRs go through a combined branch.
- Update a PR branch by **rebasing** onto `main`, never by merging `main` into it. Merge with a
  normal merge commit. Never squash, never use `--rebase`, `--admin`, or `--auto`.
- `all-systems-passed` comes from the `Flake build` workflow and takes 5–20 minutes (longer
  for full runs). A new push cancels the previous run for that PR.
- The repository deletes head branches after merge, and GitHub retargets PRs stacked on them
  to `main`.
- The scheduled `flake.lock` update PR has GitHub auto-merge enabled and merges on its own once CI
  passes. Treat a PR that becomes merged while waiting as merged.

## 1. Build the queue

```bash
git fetch origin main
gh pr list --state open --limit 100 --json number,title,headRefName,baseRefName,isDraft,author,isCrossRepository,labels,reviewDecision,mergeable,mergeStateStatus,headRefOid
```

Exclude, and report why:

- drafts, and PRs labeled `do-not-merge`, `wip`, or similar;
- PRs whose review decision is `CHANGES_REQUESTED`;
- cross-repository (fork) PRs, which need manual review;
- PRs not targeting `main` unless their base PR is also in the queue (queue them after it).

Order the queue by PR number, oldest first, with stacked PRs after their base. Show the
queue and the exclusions to the user, then proceed without waiting for confirmation.

## 2. Combine two or more PRs

Skip this section when the queue holds one PR.

1. Create a worktree with a new branch from `origin/main`, such as `chore(flake)/combine-prs`.
2. Merge each PR head in queue order. Do not rebase, squash, or cherry-pick: the original commits
   must reach `main` unchanged, because GitHub then marks each original PR as merged.

   ```bash
   git merge --no-ff -m "chore(flake): merge #N into the combined branch" origin/<head-branch>
   ```

   On a conflict, run `git merge --abort`, leave that PR out, and record the conflict.
3. Run the validation that `AGENTS.md` requires on the combined tree. If it fails, find the PR
   that causes it, rebuild the branch without it, and record the reason.
4. Push the branch and open a PR to `main` that lists the PRs it contains.
5. Land that PR with section 3. If its CI fails because of one PR, leave that PR out and repeat.
6. Confirm that each original PR shows as merged. If someone pushed to one meanwhile, its new
   commits are not in `main`; report it and leave it open. Delete head branches that remain
   only for PRs that show as merged.

## 3. Land a PR

For the combined PR, or the only PR in the queue, `N`:

1. **Refresh.** `gh pr view N --json state,headRefOid,baseRefName,mergeable,mergeStateStatus`.
   Skip it if it is no longer open.
2. **Rebase if stale.** If the head does not contain current `origin/main`
   (the second command fails):

   ```bash
   git fetch origin main <head-branch>
   git merge-base --is-ancestor origin/main <head-sha>
   gh pr update-branch N --rebase
   ```

   If GitHub reports conflicts, skip the PR and record the conflict; do not resolve it
   unless the user asks. After the rebase, read the new `headRefOid`.
   If the PR is already up to date and `all-systems-passed` passed on its head, merge it
   at once.
3. **Wait for CI.** Run the wait script as a background command if your environment
   supports one and notifies you when it exits; otherwise run it in the foreground with the
   longest allowed command timeout and run it again if it is cut off. Do not write your own
   `sleep` loops:

   ```bash
   python3 .agents/skills/merge-prs/wait-for-ci.py N --sha <head-sha>
   ```

   It polls every 90 seconds, times out after 90 minutes, and exits with:

   | Exit | Meaning | Action |
   | --- | --- | --- |
   | 0 | `all-systems-passed` succeeded on that SHA | merge |
   | 1 | check failed; failed jobs are listed | see step 5 |
   | 2 | timed out | inspect the run with `gh run list`; rerun the wait or skip |
   | 3 | PR closed or merged elsewhere | record and continue |
   | 4 | someone pushed to the PR | restart from step 1 |

4. **Merge** only the SHA that passed:

   ```bash
   gh pr merge N --merge --match-head-commit <head-sha>
   ```

   Keep the default merge commit subject, which uses the PR title. If `main` moved
   since the rebase, or GitHub rejects the merge because the head changed, return to step 1. Confirm with
   `gh pr view N --json state,mergeCommit`, then `git fetch origin main`.
5. **On failure**, read the failure: `gh run view <run-id> --log-failed | tail -n 80`.
   - Infrastructure errors (runner loss, network timeouts, cache or download failures): rerun
     once with `gh run rerun <run-id> --failed`, then wait again.
   - Otherwise stop, and summarize the failing job and error. Do not push fixes unless the user
     asks.

Work through skipped PRs only if the user asks.

## 4. Report

List merged PRs with merge commit SHAs, and skipped PRs with the reason and a link. Note
that rebased branches were force-pushed, so local checkouts of them have diverged; update
them with `git fetch` and `git reset --hard origin/<branch>` after checking for local work.
