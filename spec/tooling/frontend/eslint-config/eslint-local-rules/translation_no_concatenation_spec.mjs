/* eslint-disable no-template-curly-in-string -- the cases are source code under test */
import { RuleTester } from 'eslint';
import vueEslintParser from 'vue-eslint-parser';
import { translationNoConcatenation } from '../../../../../tooling/eslint-config/eslint-local-rules/translation_no_concatenation';

const ruleTester = new RuleTester({
  languageOptions: {
    parser: vueEslintParser,
    ecmaVersion: 2022,
    sourceType: 'module',
  },
});

const concatenation = { messageId: 'concatenation' };
const interpolation = { messageId: 'interpolation' };

ruleTester.run('translation-no-concatenation', translationNoConcatenation, {
  valid: [
    { code: `__('Hello')` },
    { code: `sprintf(__('Hello %{name}'), { name })` },
    { name: 'allows `+` with a non-string operand', code: `icon + __('Hello')` },
    { name: 'allows `+` with a non-string operand after the call', code: `__('Hello') + icon` },
    { code: `count + 1` },
    { code: `'a' + 'b'` },
    { code: `a - __('Hello')` },
    { code: `[__('a'), __('b')].join(', ')` },
    { name: 'allows interpolating only the translation call', code: '`${__("Hello")}`' },
    { name: 'allows template literals without a translation call', code: '`Hello ${name}`' },
    { name: 'allows HTML around a whole translation', code: '`<p>${s__("Foo|Bar")}</p>`' },
    {
      name: 'allows HTML with an attribute expression',
      code: '`<p class="${cls}">${s__("Foo|Bar")}</p>`',
    },
    {
      name: 'allows several wrapped translations',
      code: '`<span>${__("a")}</span><span>${__("b")}</span>`',
    },
    { name: 'allows a link around a translation', code: '`<a href="${url}">${__("Link")}</a>`' },
    {
      name: 'allows an attribute that holds only a translation',
      code: '`<img alt="${__("Avatar")}">`',
    },
    {
      name: 'allows an attribute selector',
      code: '`[aria-label="${__("Dismiss")}"]`',
    },
    {
      name: 'allows an attribute selector with a match operator',
      code: "`[data-title^='${__('Dismiss')}']`",
    },
    {
      filename: 'test.vue',
      code: `<template><span>{{ __('Foo') }}</span></template>`,
    },
    {
      filename: 'test.vue',
      code: `<template><span :title="icon + __('Foo')" /></template>`,
    },
    {
      filename: 'test.vue',
      code: '<template><span>{{ `<b>${__("Foo")}</b>` }}</span></template>',
    },
  ],
  invalid: [
    { code: `__('Hello') + ' world'`, errors: [concatenation] },
    { code: `'Hello ' + __('world')`, errors: [concatenation] },
    { code: `__('Hello') + __('world')`, errors: [concatenation] },
    { code: 's__("Foo|Hello") + `world`', errors: [concatenation] },
    { code: `__('Hello') + ' ' + name`, errors: [concatenation] },
    { code: `name + ' ' + __('Hello')`, errors: [concatenation] },
    { code: `icon + __('Hello') + ' world'`, errors: [concatenation] },
    { code: `n__('One', 'Many', count) + '!'`, errors: [concatenation] },
    { code: '`${__("Hello")} ${name}`', errors: [interpolation] },
    { code: '`${__("Hello")} world`', errors: [interpolation] },
    { code: '`${name}: ${__("Hello")}`', errors: [interpolation] },
    { code: '`${__("Hello")}${__("world")}`', errors: [interpolation] },
    { code: '`${__("Hello")}${name}`', errors: [interpolation] },
    {
      name: 'flags text outside of the tags',
      code: '`<p>${__("Hello")}</p> world`',
      errors: [interpolation],
    },
    {
      name: 'flags text next to an inline tag, since it is one sentence',
      code: '`<p>${__("Assigned to")} <strong>${user}</strong></p>`',
      errors: [interpolation],
    },
    {
      name: 'flags translations split around an inline link',
      code: '`<p>${__("Click")} <a href="${url}">${__("here")}</a></p>`',
      errors: [interpolation],
    },
    { code: '`<p>${__("Hello")} ${name}</p>`', errors: [interpolation] },
    { code: '`<p>${name}: ${__("Hello")}</p>`', errors: [interpolation] },
    { code: '`<p>${__("Hello")}, world</p>`', errors: [interpolation] },
    {
      name: 'flags an attribute selector followed by text',
      code: '`[aria-label="${__("Dismiss")}"] span`',
      errors: [interpolation],
    },
    {
      name: 'flags an attribute selector preceded by text',
      code: '`button[title="${__("Dismiss")}"]`',
      errors: [interpolation],
    },
    {
      name: 'flags brackets around spliced text',
      code: '`[${name}: ${__("removed")}]`',
      errors: [interpolation],
    },
    {
      name: 'flags brackets around a split sentence',
      code: '`[${__("Assigned to")} ${user}]`',
      errors: [interpolation],
    },
    {
      name: 'flags text next to a translation in an attribute value',
      code: '`<img alt="${__("Avatar for")} ${name}">`',
      errors: [interpolation],
    },
    {
      name: 'flags text before a translation in an attribute value',
      code: '`<img alt="Avatar for ${__("user")}">`',
      errors: [interpolation],
    },
    {
      filename: 'test.vue',
      code: `<template><span>{{ __('Hello') + ' ' + name }}</span></template>`,
      errors: [concatenation],
    },
    {
      filename: 'test.vue',
      code: '<template><span :title="`${__(\'Hello\')} ${name}`" /></template>',
      errors: [interpolation],
    },
    {
      filename: 'test.vue',
      code: `<script>export default { computed: { label() { return __('Hello') + ' ' + this.name; } } };</script><template><div /></template>`,
      errors: [concatenation],
    },
  ],
});
