---
name: fix-when-in-test-titles
description: >
  Move "when ..." conditions out of Jest `it`/`test` titles into `describe` blocks with a
  `beforeEach`, for the `local-rules/no-when-in-test-title` ESLint rule. Use when that rule
  fails, when asked to fix or migrate "when" test titles, or to work through the files in
  `.eslint_todo/local-rules-no-when-in-test-title.mjs`.
argument-hint: "<directory_or_file>  e.g. spec/frontend/badges/"
---

# fix-when-in-test-titles

A codemod splits the titles. This skill runs it, then does what it can't: move
each test's setup into a `beforeEach`, and split the titles it skipped. Run
every command from the repository root.

## Target shape

The target shape is in `.ai/principles/distilled/testing-jest.md`, under
`### Test structure`. Read that section. Do not restate or change it here.

## 1. Run the codemod

```shell
node scripts/frontend/codemods/no_when_in_test_title.mjs <path>
```

It splits `it('does Y when X')` and `it('when X, it does Y')` into
`describe('when X') { it('does Y') }`, and merges adjacent tests that have the
same condition. This doesn't change what the tests run. It renames them, so the
codemod also renames their keys in each spec's `__snapshots__` file, and runs
Prettier on the files it changes.

It prints the files it changed, then the residual sites it did not touch
(`file:line:column`, in the file as it is after the codemod). Keep both lists.
To preview without writing, add `--list`.

## 2. Run the changed specs

```shell
yarn jest --ci <changed files>
```

Use `--ci`, as CI does, and never `-u`. The codemod only renamed snapshot keys,
so a snapshot failure means the rendered output changed.

The title split should not make any test fail. For each failing file, check
whether it fails without your change too. Save your version, write the `HEAD`
version in its place, run Jest, and put your version back. Swap each spec's
`__snapshots__/<spec>.snap` file along with it, if it has one. Otherwise the
`HEAD` spec runs against the renamed snapshot keys and fails for the wrong
reason:

```shell
for f in <failing specs and their .snap files>; do cp "$f" "$f.fixed" && git show "HEAD:$f" > "$f"; done
yarn jest --ci <failing specs>
for f in <failing specs and their .snap files>; do mv "$f.fixed" "$f"; done
```

Don't use `git stash`: other agents may share the checkout. If the same tests
fail on `HEAD`, the failure already existed. Leave it alone. Use the same check
after steps 3 and 4.

## 3. Move the setup into a `beforeEach`

In each changed file, go through every new `describe('when ...')`. Move the
statements that set up the condition, before the first assertion, into a
`beforeEach` in that `describe`. Never change an assertion.

- Count calls to custom assertion helpers, such as `expectToHaveError()` or
  `expectGraphQLCalls()`, as assertions. Only the setup before them moves.
- Turn `const` setup into a `let` declared in the `describe` scope, and assign
  it in the `beforeEach`.
- When several tests in one `describe` share the same setup, put it in one
  `beforeEach`, and keep each test's own act in its `it`.
- An act that is itself an assertion, such as `await expect(save()).rejects`,
  stays in the `it`.
- If the test acts again after an assertion, it checks a sequence. Leave it as
  it is, and fix it with the sequence check below.

Moving setup into a `beforeEach` changes timing: Jest flushes pending promises
between `beforeEach` and `it`, so a request can now resolve, or an event fire,
before the assertions run. Run the specs again. For a test that fails only
after the move:

- If the test checks what happens before async work settles, move the
  statement that starts that work back into the `it`. A `describe('when X')`
  whose setup stays in its `it` is fine here, because the timing is what the
  test checks.
- If the test expects the work to have settled, keep the `beforeEach` and make
  the wait explicit there: `await waitForPromises()` or `await nextTick()`.

Then check every new `describe('when ...')` once more. Review flags each of these:

- The block has no `beforeEach`, and the act that creates its condition still
  runs in the `it`. Move that act into a `beforeEach`, unless the timing rule
  above keeps it in the `it`.
- The `it` asserts, acts, then asserts again. It checks a sequence, so move it
  out of the new `describe`, keep it as one `it`, and reword its title without
  "when". Remove the `describe` if it is then empty.
- The block repeats its parent's condition. Remove the wrapper, move its tests
  into the parent, and drop setup the parent's `beforeEach` already does. If
  setup is left that only these tests need, keep the block and rename it to
  that condition instead.
- Only the parent's setup creates the condition. Remove the new `describe`, and
  rename the parent `describe` or the `it` (without "when") to carry the
  condition. Rename the snapshot key of every test whose full name changed,
  including every test under a renamed parent.
- A comment that moved with the code now counts as changed. Delete it when it
  restates the next line.

Each of these fixes changes the full name of the tests it moves or renames.
Rename their keys in the `__snapshots__` file too.

## 4. Finish what the codemod skipped

Find the residual sites with the ESLint command from step 5. The codemod skips:

- More than one "when" in the title.
- A split that would cut a phrase in half: inside brackets or quotes, or after
  a word like "only", "and" or "of".
- `it.each` titles and template-literal titles.
- A title whose `describe` would clash with a sibling `describe` or test title,
  or a merge into a `describe` that holds hooks or declarations.

Fix them by hand into the target shape, with the setup in a `beforeEach` as in
step 3:

- For `it.each`, move the condition into a `describe.each` over the same
  table. The `$placeholder` interpolation works in the `describe` title:
  `describe.each(table)('when $state', ({ state }) => { ... })`.
- For a clash, move the test into the existing `describe`, and put only the
  setup both tests share in its `beforeEach`.
- When a title really describes behavior and not a condition, reword it so it
  does not need "when".
- The codemod copies titles as they are. If a `describe` title it created is
  wrong or unclear, fix it while you're in the file.
- If you rename a test by hand and it has a snapshot, rename its key in the
  `__snapshots__` file too, so the snapshot content stays checked.

## 5. Verify

Files in `.eslint_todo/local-rules-no-when-in-test-title.mjs` have the rule
turned off, so turn it on explicitly when you lint them:

```shell
npx eslint --rule '{"local-rules/no-when-in-test-title":"error"}' <changed files>
yarn jest --ci <changed files>
node scripts/frontend/generate_eslint_todo_list.mjs local-rules/no-when-in-test-title
```

The todo list must only lose files. Commit the regenerated
`.eslint_todo/local-rules-no-when-in-test-title.mjs` with the specs.

## Batching

Work one directory at a time, and open one merge request per batch, so each
review stays small. Mention the codemod in the merge request description, so
reviewers can focus on the hand-written changes.

## Code

The rule is in `tooling/eslint-config/eslint-local-rules/no_when_in_test_title.mjs`.
Run its specs with:

```shell
npx vitest run -c vitest.eslint.config.mjs spec/tooling/frontend/eslint-config/eslint-local-rules/no_when_in_test_title_spec.mjs
```
