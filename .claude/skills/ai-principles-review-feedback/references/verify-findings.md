# Verify each finding against the SSOT

Resolve the principle's sources through
[`.ai/principles/manifest.yml`](../../../../.ai/principles/manifest.yml): each entry
lists its `sources` (SSOT doc paths) and an optional `baseline`.

```bash
git show <distilled_at_sha>:doc/development/<source>.md
```

**Verify state claims against `master`, not against the merge request.** A
finding can be wrong in the opposite direction: correct about the diff but
reasoning from the merge request description rather than the repository. A claim
that something is missing — a heading, an anchor, a file — has to be checked with
`git show master:<path>`, because the reviewer may not have looked there.

**Findings on the tooling merge requests count too.** Changes to the gem, the
policy documentation, and this skill are reviewed by the same automation, and its
findings there are as load-bearing as on a sync MR: hand-written prose and code
get no distillation guard at all. Apply this same procedure to them.

Then classify the finding into exactly one of four outcomes:

| Outcome          | Meaning                                                         | Action                                    |
| ---------------- | --------------------------------------------------------------- | ----------------------------------------- |
| Content defect   | The distilled text misstates, garbles, or contradicts the SSOT. | Fix on the sync branch.                   |
| Content gap      | An SSOT-supported rule the distillation dropped.                | Restore on the sync branch.               |
| Distiller defect | The root cause is the tooling, not this run's output.           | Fix the output **and** escalate (step 7). |
| Judgment call    | The output is correct but could be closer to the source.        | Reply in the thread with your reasoning. Do not necessarily edit files. |
