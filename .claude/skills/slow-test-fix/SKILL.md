---
name: slow-test-fix
description: >
  Speed up one slow RSpec file in gitlab-org/gitlab: profile it, pick a
  technique from the slow test techniques page, keep every assertion, prove
  the gain with repeated timings, and link the fix to its slow-file issue.
  Use when asked to fix, speed up, or profile a slow spec file, or to work on
  a slow-file issue (label automation:slow-test-file in
  gitlab-org/quality/test-failure-issues).
argument-hint: "<spec_file>  e.g. ee/spec/models/ee/project_spec.rb"
version: 1.0.0
---

# Speed up a slow test file

The techniques, their examples, and the profile-to-technique table are in
`doc/development/testing_guide/slow_test_fixes.md`. Read it before you change
anything. This skill adds how to measure the change and how to record it.

## Measure

1. Profile the file before you change it, with the commands under "Measure
   first" on the techniques page. Find where the time goes, starting with
   the factories that take the most time and the slowest `let` and `before`
   blocks.
2. Time the file without profilers. Because profilers slow a run down,
   never compare a profiled run with an unprofiled one.
3. Compare the default branch's version and your version by the median of at
   least 3 runs each. Use CI job times when you have them. One slow run,
   often the first after a cold start, pulls a mean up.

## Change

1. Pick the technique the profile points to.
2. If an approach did not help, revert it before you try a different one.
3. Check the change against "Keep a speed-up safe" in
   `doc/development/testing_guide/best_practices.md`. Never change an
   assertion to save time.
4. If a random-order run shows that sharing a record breaks an example, fix
   only that record, with the helpers under "Create shared records once" on
   the techniques page. Keep the rest of the speed-up.
5. A change to a shared context, shared example, helper, or factory reaches
   other specs. Run the specs that use it too and list them in the merge
   request. If you may change only the spec file, name the shared change in
   the merge request instead of making it.

## Record the fix

Put the slow-file issue's URL in the merge request description. The weekly
techniques flow finds fixes through the merge requests related to each
slow-file issue and adds new techniques to the techniques page from them.
Without the link, the flow cannot find the fix.
