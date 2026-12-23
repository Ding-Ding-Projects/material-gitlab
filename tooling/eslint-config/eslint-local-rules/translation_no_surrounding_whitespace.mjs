import { defineTemplateBodyVisitor } from './utils/eslint_parsing_utils.mjs';
import {
  getMessageArguments,
  getStaticString,
  isNamespaced,
  isTranslationCall,
} from './utils/translation_calls.mjs';

const DOCS_URL = 'https://docs.gitlab.com/development/i18n/externalization/';

export const MESSAGES = {
  leading: `Translatable strings must not start with whitespace. Move the space outside of the translation call. See ${DOCS_URL}.`,
  trailing: `Translatable strings must not end with whitespace. Move the space outside of the translation call. See ${DOCS_URL}.`,
  afterNamespace: `Translatable strings must not start with whitespace after the \`Namespace|\` prefix. See ${DOCS_URL}.`,
};

/**
 * Flags leading or trailing whitespace in the literal `msgid` arguments of `__`, `s__` and `n__`
 * (both arguments of `n__`). For `s__` and `n__`, whitespace right after the last `|` is flagged
 * too. `|` has no special meaning in `__`. Newlines at either end are ignored, since they are
 * collapsed before the msgid is extracted.
 */
export const translationNoSurroundingWhitespace = {
  meta: {
    type: 'suggestion',
    docs: {
      description:
        'Disallow leading or trailing whitespace in the strings passed to `__`, `s__` and `n__`',
    },
    schema: [],
    messages: MESSAGES,
  },
  create(context) {
    const checkCall = (call) => {
      if (!isTranslationCall(call)) return;

      getMessageArguments(call).forEach((arg) => {
        const value = getStaticString(arg);
        if (value === null) return;

        if (/^\s/.test(value)) context.report({ node: arg, messageId: 'leading' });
        if (/\s$/.test(value)) context.report({ node: arg, messageId: 'trailing' });

        if (isNamespaced(call)) {
          const separator = value.lastIndexOf('|');
          if (separator !== -1 && /^\s/.test(value.slice(separator + 1))) {
            context.report({ node: arg, messageId: 'afterNamespace' });
          }
        }
      });
    };

    const visitor = { CallExpression: checkCall };

    return defineTemplateBodyVisitor(context, visitor, visitor);
  },
};
