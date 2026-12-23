import { RuleTester } from 'eslint';
import vueEslintParser from 'vue-eslint-parser';
import { translationNoSurroundingWhitespace } from '../../../../../tooling/eslint-config/eslint-local-rules/translation_no_surrounding_whitespace';

const ruleTester = new RuleTester({
  languageOptions: {
    parser: vueEslintParser,
    ecmaVersion: 2022,
    sourceType: 'module',
  },
});

const leading = { messageId: 'leading' };
const trailing = { messageId: 'trailing' };
const afterNamespace = { messageId: 'afterNamespace' };

ruleTester.run('translation-no-surrounding-whitespace', translationNoSurroundingWhitespace, {
  valid: [
    { code: `__('Hello world')` },
    { code: `s__('Namespace|Hello world')` },
    { code: `n__('One item', '%d items', count)` },
    { code: `__(\`Hello world\`)` },
    { name: 'allows inner whitespace', code: `__('Hello  world')` },
    { name: 'ignores `|` in `__`', code: `__('a | b')` },
    { name: 'ignores `|` in `__` without a space before it', code: `__('a |b')` },
    { name: 'ignores dynamic arguments', code: `__(message)` },
    { name: 'ignores template literals with expressions', code: `__(\`\${prefix} \`)` },
    { name: 'ignores other functions', code: `sprintf(' %{a} ', { a })` },
    { name: 'ignores unrelated calls', code: `foo(' bar ')` },
    { name: 'allows `|` without a space after it in `s__`', code: `s__('Namespace|Hello |world')` },
    { name: 'does not check the `n__` count', code: `n__('One item', '%d items', ' ')` },
    { name: 'ignores a trailing newline, since it is collapsed', code: `__('Hello\\n')` },
    { name: 'ignores a multi-line template literal', code: `__(\`\n  Cannot show preview\n\`)` },
    {
      filename: 'test.vue',
      code: `<template><span>{{ s__('Foo|Bar') }}</span></template>`,
    },
    {
      filename: 'test.vue',
      code: `<template><span :title="__('Bar')" /></template>`,
    },
  ],
  invalid: [
    { code: `__(' Hello')`, errors: [leading] },
    { code: `__('Hello ')`, errors: [trailing] },
    { code: `__(' Hello ')`, errors: [leading, trailing] },
    { code: `__('\\tHello')`, errors: [leading] },
    { code: `__(\` Hello\`)`, errors: [leading] },
    { code: `s__(' Namespace|Hello')`, errors: [leading] },
    { code: `s__('Namespace|Hello ')`, errors: [trailing] },
    { code: `s__('Namespace| Hello')`, errors: [afterNamespace] },
    { code: `s__('Namespace| Hello ')`, errors: [trailing, afterNamespace] },
    {
      name: 'flags a newline after the namespace, since it collapses to a space',
      code: `s__('Namespace|\\n Hello')`,
      errors: [afterNamespace],
    },
    {
      name: 'checks after the last `|` in `s__`, which is the text shown at runtime',
      code: `s__('Namespace|Hello | world')`,
      errors: [afterNamespace],
    },
    { code: `n__(' One item', '%d items', count)`, errors: [leading] },
    { code: `n__('One item', '%d items ', count)`, errors: [trailing] },
    { code: `n__('One item ', '%d items ', count)`, errors: [trailing, trailing] },
    {
      name: 'treats `|` as a namespace separator in `n__`',
      code: `n__('a | b', 'c | d', count)`,
      errors: [afterNamespace, afterNamespace],
    },
    {
      code: `n__('Runners| One', 'Runners| Many', count)`,
      errors: [afterNamespace, afterNamespace],
    },
    {
      filename: 'test.vue',
      code: `<template><span>{{ __('Bar ') }}</span></template>`,
      errors: [trailing],
    },
    {
      filename: 'test.vue',
      code: `<template><span :title="s__('Foo| Bar')" /></template>`,
      errors: [afterNamespace],
    },
    {
      filename: 'test.vue',
      code: `<script>export default { computed: { label() { return __(' Bar'); } } };</script><template><div /></template>`,
      errors: [leading],
    },
  ],
});
