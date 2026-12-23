const TRANSLATION_FUNCTIONS = new Set(['__', 's__', 'n__']);

export const isTranslationCall = (node) =>
  node?.type === 'CallExpression' &&
  node.callee.type === 'Identifier' &&
  TRANSLATION_FUNCTIONS.has(node.callee.name);

// `s__` and `n__` split the translation on `|` and keep the last part, so `|` separates a namespace.
export const isNamespaced = (call) => call.callee.name === 's__' || call.callee.name === 'n__';

// Mirrors `ensureSingleLine` in `~/locale`: a whitespace run holding a newline becomes one space,
// or nothing at the start and end of the string.
const toSingleLine = (str) =>
  /[\r\n]/.test(str)
    ? str
        .split(/\s*[\r\n]+\s*/)
        .filter((part) => part !== '')
        .join(' ')
    : str;

/**
 * The msgid of a literal or an expression-free template literal, as extracted and looked up at
 * runtime (newlines collapsed). `null` for anything else.
 */
export const getStaticString = (node) => {
  if (node?.type === 'Literal' && typeof node.value === 'string') return toSingleLine(node.value);
  if (node?.type === 'TemplateLiteral' && node.expressions.length === 0) {
    return toSingleLine(node.quasis[0].value.cooked);
  }
  return null;
};

/**
 * The arguments of a translation call that hold a `msgid`: the singular and plural for `n__`.
 */
export const getMessageArguments = (call) =>
  call.callee.name === 'n__' ? call.arguments.slice(0, 2) : call.arguments.slice(0, 1);
