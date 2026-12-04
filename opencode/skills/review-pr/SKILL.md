---
name: Review PR
description: Run a GitHub pull request through OpenCode's Review agent and relay its verdict. Use when the user asks to review a PR or recheck a previous review.
---

# Review PR

A PR review covers a dedicated local checkout, test-only changes and their publication to that PR's branch, and updates to its review comment, verdict labels, and draft status. Pass through narrower instructions, such as a findings-only request. Review alone does not authorize production fixes, a rebase or force-push, merging, or changes to other checkouts or resources.

## Procedure

1. **Identify the revision.** Use `gh pr view` to verify the full GitHub PR URL,
   that the PR is open, and the current `headRefOid` and `baseRefOid`. Establish
   the head repository and branch separately from the base, especially for
   forks. Review the submitted revision; do not update its branch just because
   it is behind its base.
2. **Prepare the checkout.** Use this workflow only for PRs whose project
   configuration and code you trust to run on the host. A worktree is not
   a sandbox. Fetch the base branch and `refs/pull/<number>/head` from the
   verified base repository. Use a new dedicated worktree, for example
   `git worktree add --detach "$review_dir" "$head_sha"`, or a separate clone.
   Verify that it is clean, its `HEAD` is the PR head, and the base commit is
   available locally. Leave the author's checkout and existing work alone;
   do not use a managed research checkout.
3. **Start independently.** Do not run two reviews of the same PR at once.
   From the review checkout, start a new primary `review` session without
   continuation or fork flags. Give it the PR URL, verified SHAs, and any
   explicit limits on review authority, not the authoring transcript.

   ```sh
   opencode run --agent review --title "Review $pr" \
     "Review $pr at head $head_sha and base $base_sha in this checkout."
   ```

   Let the invocation finish and read the reviewer's final report; an exit
   status is not a verdict. Record the checkout path and native session ID in
   the hand-off. Find the ID by title and directory in
   `opencode session list --format json`.

4. **Handle blockers.** `opencode run` cannot take interactive approvals or
   answers. If human input is needed, open the verified session in the native
   TUI with `opencode --session "$review_session"`, not `--auto`. After an
   interruption or lost result, inspect the session, checkout, and PR before
   retrying; a push or metadata update may have succeeded. If separately
   authorized to fix production findings, incorporate the reviewer's pushed
   test commits without losing authoring work.
5. **Recheck.** Fetch and verify the current head and base again. Confirm the
   `review` session and its jobs have settled and it still points to the review
   checkout on the same OpenCode service. Fast-forward only that clean checkout
   to the new head, for example with `git merge --ff-only "$head_sha"`. Send the
   follow-up to the verified session ID:

   ```sh
   opencode run --session "$review_session" \
     "Recheck $pr at head $head_sha and base $base_sha against your prior findings."
   ```

   `--session` can create a session if the ID does not exist; do not use
   `--continue` to guess. If the session or checkout is unavailable, or the
   checkout is dirty or has diverged, preserve the old work and start a fresh
   review with the previous report as context.

6. **Finish.** Report the verdict and reviewed SHAs, test changes and checks,
   publication status, and open findings. Confirm the PR still matches the
   reviewed revision; later changes are not covered. Remote CI and merging
   are separate.
