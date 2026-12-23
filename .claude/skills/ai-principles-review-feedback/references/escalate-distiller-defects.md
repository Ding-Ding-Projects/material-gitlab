# Escalate distiller defects

A finding whose root cause is the tooling will recur every week until it is
fixed. Close the loop:

- Open an issue against the gem describing the **mechanism**, not just the
  symptom: which component produced the wrong output, and under what input.
  Pattern: [#611145](https://gitlab.com/gitlab-org/gitlab/-/issues/611145).
- Append each content-loss instance to the tracking issue
  [#604659](https://gitlab.com/gitlab-org/gitlab/-/issues/604659), so the
  failure rate is measurable rather than anecdotal.

Both are write operations outside the standing authorization: draft them and
wait for approval, but do it once at the end, not mid-loop.
