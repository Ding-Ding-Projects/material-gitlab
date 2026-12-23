import { defineTemplateBodyVisitor } from './utils/eslint_parsing_utils.mjs';
import { isTranslationCall } from './utils/translation_calls.mjs';

const DOCS_URL = 'https://docs.gitlab.com/development/i18n/externalization/';

export const MESSAGES = {
  concatenation: `Do not concatenate translated strings, since word order differs between languages. Translate the whole sentence with a placeholder, for example \`sprintf(__('Hello %{name}'), { name })\`. See ${DOCS_URL}.`,
  interpolation: `Do not interpolate a translated string into a larger string, since word order differs between languages. Translate the whole sentence with a placeholder, for example \`sprintf(__('Hello %{name}'), { name })\`. See ${DOCS_URL}.`,
};

const EXPRESSION = '\u0000';
const TRANSLATION = '\u0001';
const TAG_BOUNDARY = '\u0002';

const INLINE_TAGS = new Set(
  'a abbr b bdi bdo cite code em i kbd mark q s small strong sub sup time u'.split(' '),
);

// Inline formatting tags do not start a new text node, so text around them is one sentence.
const isInlineTag = (tag) => INLINE_TAGS.has(/^<\/?([a-z][\w-]*)/i.exec(tag)?.[1].toLowerCase());

const isPlus = (node) => node.type === 'BinaryExpression' && node.operator === '+';

const isStringLike = (node) =>
  (node.type === 'Literal' && typeof node.value === 'string') || node.type === 'TemplateLiteral';

const flattenPlus = (node) =>
  isPlus(node) ? [...flattenPlus(node.left), ...flattenPlus(node.right)] : [node];

const isTranslationJoin = (a, b) =>
  (isTranslationCall(a) && (isStringLike(b) || isTranslationCall(b))) ||
  (isTranslationCall(b) && isStringLike(a));

const rawText = (quasi) => quasi.value.cooked ?? quasi.value.raw;

// An attribute value that holds a translation must hold nothing else.
const hasSplicedAttribute = (tag) =>
  [...tag.matchAll(/=\s*(["'])(.*?)\1/g)].some(
    ([, , value]) => value.includes(TRANSLATION) && value !== TRANSLATION,
  );

/**
 * An HTML template whose text nodes and translated attribute values each hold at most one `${}`
 * expression, such as `<p>${__('a')}</p>`, wraps a whole sentence in markup rather than splicing
 * sentences together. Inline formatting tags do not split a text node, so
 * `<p>${__('a')} <strong>${name}</strong></p>` is flagged.
 */
const isHtmlWrapper = (node) => {
  const source = node.quasis
    .map((quasi, index) => {
      if (index >= node.expressions.length) return rawText(quasi);
      const marker = isTranslationCall(node.expressions[index]) ? TRANSLATION : EXPRESSION;
      return rawText(quasi) + marker;
    })
    .join('')
    .trim();
  if (!source.startsWith('<') || !source.endsWith('>')) return false;

  const tags = source.match(/<[^>]*>/g) ?? [];
  if (tags.some((tag) => hasSplicedAttribute(tag))) return false;

  return source
    .replace(/<[^>]*>/g, (tag) => (isInlineTag(tag) ? '' : TAG_BOUNDARY))
    .split(TAG_BOUNDARY)
    .every((text) => ['', EXPRESSION, TRANSLATION].includes(text.trim()));
};

const isAttributeSelector = (node) =>
  node.expressions.length === 1 &&
  /^\[[\w-]+[~|^$*]?=["']$/.test(rawText(node.quasis[0])) &&
  /^["']\]$/.test(rawText(node.quasis[1]));

const isOnlyExpression = (node) =>
  node.expressions.length === 1 && node.quasis.every((quasi) => rawText(quasi) === '');

/**
 * Flags translated strings that are spliced into other strings:
 * - `+` between a `__`/`s__`/`n__` call and a string, a template literal or another translation
 *   call, for example `__('Hello') + ' ' + name`. `+` with other operands, such as
 *   `icon + __('x')`, is allowed.
 * - Template literals that interpolate a translation call next to other text or expressions,
 *   for example `${__('Hello')} ${name}`.
 *
 * Template literals are allowed when they only hold the translation call, when they are HTML
 * markup around whole text nodes or attribute values (`<p>${__('x')}</p>`), or when they are
 * attribute selectors with a single expression (`[aria-label="${__('Dismiss')}"]`).
 */
export const translationNoConcatenation = {
  meta: {
    type: 'suggestion',
    docs: {
      description:
        'Disallow concatenating or interpolating the results of `__`, `s__` and `n__` into other strings. Whole-text HTML templates and attribute selectors are allowed.',
    },
    schema: [],
    messages: MESSAGES,
  },
  create(context) {
    const visitor = {
      BinaryExpression(node) {
        // Only handle the outermost `+` so that a chain is reported once.
        if (!isPlus(node) || isPlus(node.parent)) return;

        const operands = flattenPlus(node);
        if (operands.some((operand, i) => i > 0 && isTranslationJoin(operands[i - 1], operand))) {
          context.report({ node, messageId: 'concatenation' });
        }
      },
      TemplateLiteral(node) {
        if (!node.expressions.some((expression) => isTranslationCall(expression))) return;
        if (isOnlyExpression(node) || isHtmlWrapper(node) || isAttributeSelector(node)) return;

        context.report({ node, messageId: 'interpolation' });
      },
    };

    return defineTemplateBodyVisitor(context, visitor, visitor);
  },
};
