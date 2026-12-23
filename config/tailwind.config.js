const plugin = require('tailwindcss/plugin');
const { defaultExtractor } = require('tailwindcss/lib/lib/defaultExtractor');
const tailwindDefaults = require('@gitlab/ui/tailwind.defaults');
const { tailwindContainerQueriesPlugin } = require('@gitlab/ui/tailwind_cqs_mqs_plugin');

const extractCandidates = defaultExtractor({
  tailwindConfig: { prefix: tailwindDefaults.prefix, separator: ':' },
});
const CANDIDATE_LINE = new RegExp(`${tailwindDefaults.prefix}|\\[[^\\s:'"\`]+:`);

// Tailwind calls the extractor once per line. Every class we use carries the prefix or is an
// arbitrary property, so lines with neither skip Tailwind's slow candidate regexes.
const extractPrefixedCandidates = (line) =>
  CANDIDATE_LINE.test(line) ? extractCandidates(line) : [];

// Expands a link's click target to cover its closest positioned ancestor, which
// must therefore be positioned (for example with `gl-relative`).
const stretchedLinkPlugin = plugin(({ addUtilities }) => {
  addUtilities({
    '.stretched-link': {
      '&::after': {
        position: 'absolute',
        inset: '0',
        content: '""',
      },
    },
  });
});

/** @type {import('tailwindcss').Config} */
module.exports = {
  presets: [tailwindDefaults],
  darkMode: ['variant', ['&:where(.dark *)']],
  content: {
    files: [
      './{ee,jh,}/app/assets/javascripts/**/*.{vue,js}',
      '!./app/assets/javascripts/locale/',
      './{ee,jh,}/app/helpers/**/*.rb',
      './{ee,jh,}/app/components/**/*.{haml,rb}',
      './{ee,jh,}/app/views/**/*.haml',
      './node_modules/@gitlab/ui/src/**/*.{vue,js}',
      './node_modules/@gitlab/duo-ui/dist/**/*.{vue,js}',
    ],
    extract: { DEFAULT: extractPrefixedCandidates },
  },
  blocklist: [
    // Prevents an irrelevant util from being generated.
    // In the long run, we'll look into disabling arbitrary values altogether, which should prevent
    // this from happening. For now, we are simply blocking the only problematic occurrence.
    '[link:page-slug]',
  ],
  corePlugins: {
    container: false,
  },
  plugins: [tailwindContainerQueriesPlugin(), stretchedLinkPlugin],
  theme: {
    extend: {
      containers: {
        sm: '576px',
        md: '768px',
        lg: '992px',
        xl: '1200px',
      },
    },
  },
};
