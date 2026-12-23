# Validate, commit, push, and reply

Run the guards, commit, and push from the checkout of the MR source branch.
**Run both guards** on each candidate revision before committing.
If the revision already has a commit, run both guards before pushing.
Before committing, use the status command from step 4 to check the index.
If it contains staged changes outside the intended fix, stop and report them.
If a guard or commit fails, follow [Set aside a failed fix](#set-aside-a-failed-fix)
before you continue to the next MR.

Use `env` to set variables in these commands. Some agent shells reject a bare leading `VAR=value` assignment.

```bash
scripts/lint-ai-principles-manifest.sh
env WARN_STALE=1 scripts/lint-duo-review-instructions.sh
```

If Bundler reports missing GitLab gems, run both guards with standalone Ruby.
This mode needs the `rainbow` gem installed for the Ruby on your `PATH`, not the GitLab bundle.

```bash
env RUBY_RUN=ruby scripts/lint-ai-principles-manifest.sh
env RUBY_RUN=ruby WARN_STALE=1 scripts/lint-duo-review-instructions.sh
```

Omit `WARN_STALE=1` in either mode when the MR touches a path covered by the strict Duo fence guard.
Use `ai-duo-review-instructions-owned-patterns` in `.gitlab/ci/rules.gitlab-ci.yml` to identify those paths.

Use the same Ruby runner for the guards and commit.
Use the branch's fence mode for the guards, commit, and push.
Keep the hooks enabled.
The fence guard still rejects malformed or orphaned fences.

| Ruby runner | Fence mode | Commit | Push |
| --- | --- | --- | --- |
| Bundler | Strict | `git commit -m "<subject>"` | `git push origin HEAD:refs/heads/<branch>` |
| Bundler | Warn on staleness | `env WARN_STALE=1 git commit -m "<subject>"` | `env WARN_STALE=1 git push origin HEAD:refs/heads/<branch>` |
| Standalone Ruby | Strict | `env RUBY_RUN=ruby git commit -m "<subject>"` | Blocked until the GitLab bundle is available |
| Standalone Ruby | Warn on staleness | `env RUBY_RUN=ruby WARN_STALE=1 git commit -m "<subject>"` | Blocked until the GitLab bundle is available |

`RUBY_RUN` changes only the two guard scripts' Ruby runner.
The `danger` and `commit-message-linting` pre-push hooks still call `bundle exec` directly.
After committing, record the MR URL, source branch, original MR `sha`, and fix SHA in the work log.
Mark the fix as pending until GitLab shows the pushed revision.
If the bundle is unavailable, keep the local commit and report the branch, commit SHA, and blocker.
Wait for a successful push before publishing replies about the fix.
Do not request a new review or mark the MR ready while the fix is local.
When the bundle is available, use step 4 to resume the pending fix.
Rerun both guards with Bundler before pushing.

**Push one branch at a time.** Before each push, make sure `<branch>` is the checked-out MR source branch.
Repeat the status check from step 4 before pushing. If the check fails, skip the push and report the reason.
The pre-push hook selects changed files from `HEAD` and runs the guard in the current worktree.

After a timeout, check both the remote branch and the MR head before retrying.
If the branch advanced but the MR head remains stale, report the mismatch.
Do not rewind the branch as part of the normal loop.

**Approvals.** The project sets `selective_code_owner_removals`, so pushing a
file revokes that file's code-owner approval. Batch all fixes for a branch into
one push. Check for affected approvals before pushing.
If a push would revoke an existing code owner approval, ask first unless the batch approval explicitly covers that consequence.
Report any revoked approvals.

Check that GitLab shows the pushed revision. Clear the pending status in the work log after this check.
Update the MR description to disclose any manual edits.

**Then add a reply to every unresolved review thread.** State what changed and
link the fix commit, or explain your SSOT-verified reasoning when you decline
to edit the file (rejected findings and judgment calls) so the thought process
is visible. Include every finding in a shared thread, not just the latest
reply. Do this in the same work cycle as the fix, before requesting another
review or marking the MR ready.

Draft each reply in the work log. If the batch authorization covers publication, post the reply in its original discussion.
Check the discussion first to avoid duplicate replies on resume.
After posting, check that the reply appears.

Never put `@GitLabDuo` in a reply: a mention can start an unwanted review
session. Request fresh reviews with the mutation in step 6 after pushing.

```bash
# Match the target note ID to its parent discussion ID before posting.
glab mr note create "${iid:?}" --reply "${discussion_id:?}" <<'REPLY'
<reply body from the work log>
REPLY
```

If `glab` lacks a reply flag, use the discussion reply tool with the verified discussion ID.
If the user authorizes posting without explicit publication, save replies as pending.
Do not use `glab mr note draft publish` unless the user authorizes publication of every pending reply on that MR.

**Resolve eligible GitLab Duo threads.** If batch authorization covers thread
resolution, re-read the discussion after verifying the published reply and
resolve it only when all of these hold:

- The discussion is resolvable and currently unresolved.
- Its first non-system note is authored by `GitLabDuo` (verified by exact
  `author.id` and `author.username == "GitLabDuo"`, matching step 6), and every
  other non-system note is authored by `GitLabDuo` or the current user (verified
  by exact `id` and `username` from `glab api user`). Leave any thread started
  by a human or containing a comment from another human reviewer open unless
  separately approved.
- A code fix for every finding in the thread was pushed and is shown on GitLab.
  Leave declined findings (rejected findings and judgment calls with no file
  edit) open with a published reply so human reviewers can inspect and resolve
  them, and list them in the handoff report. Never resolve a thread while a fix
  is local, pending, or failed a guard.
- The reply explaining the outcome is published and visible in the discussion.
  Never resolve a thread for a local draft or pending comment.

```bash
glab mr note resolve "${iid:?}" "${discussion_id:?}"
```

If `glab` lacks `mr note resolve`, use the discussion resolution tool with the verified discussion ID.
Check that the discussion is resolved after running the command.

## Set aside a failed fix

Use this procedure only for uncommitted edits from the current attempt.
If a fix commit exists, keep it and use the pending fix procedure above.

1. Check the commit with `git rev-parse --verify HEAD` and the branch with `git symbolic-ref --short HEAD`.
   Both must match the values from before the edit.
   Run the status check from step 4.
   If the index and worktree are clean, report the failure and continue to the next MR.
1. Identify the tracked files that this attempt changed after the clean status check.
   Use exact file paths. Do not use globs or directory paths.
   Leave files with unrelated or unknown changes untouched.
1. Set `staged_patch` and `unstaged_patch` to new absolute filenames in the MR's work log directory.
   Save both sets of changes for those files. For example, for one file:

   ```bash
   git --literal-pathspecs diff --binary --cached HEAD -- "$changed_file" > "$staged_patch"
   git --literal-pathspecs diff --binary -- "$changed_file" > "$unstaged_patch"
   ```

1. Check that both commands succeeded and that the patches contain the edits to preserve.
   Record the failure, base SHA, and patch paths in the work log.
   Restore only the files you saved, in both the index and the worktree:

   ```bash
   git --literal-pathspecs restore --source=HEAD --staged --worktree -- "$changed_file"
   ```

1. Repeat the status check from step 4.
   If the check succeeds and prints nothing, continue with the next MR.

If a check or command fails, report the blocker and any saved patch paths.
Do not bypass the clean-worktree check or restore changes you cannot attribute to this attempt.
For a later attempt, check that the base SHA still matches before you reuse either patch.
Review the staged patch first, then the unstaged patch.
