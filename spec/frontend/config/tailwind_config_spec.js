import { readFileSync } from 'node:fs';
import path from 'node:path';
import postcss from 'postcss';
import tailwindcss from 'tailwindcss/lib/plugin';
import tailwindConfig from '../../../config/tailwind.config';

const extract = tailwindConfig.content.extract.DEFAULT;

describe('tailwind.config.js', () => {
  describe('content extractor', () => {
    it.each`
      source                                                             | candidates
      ${'<div class="gl-flex md:gl-hidden">'}                            | ${['gl-flex', 'md:gl-hidden']}
      ${"'hover:!gl-bg-strong dark:gl-text-subtle -gl-mt-2'"}            | ${['hover:!gl-bg-strong', 'dark:gl-text-subtle', '-gl-mt-2']}
      ${"'@md/panel:gl-grid gl-w-[50%]'"}                                | ${['@md/panel:gl-grid', 'gl-w-[50%]']}
      ${'.gl-flex.gl-gap-3'}                                             | ${['gl-flex', 'gl-gap-3']}
      ${"class: 'gl-truncate'"}                                          | ${['gl-truncate']}
      ${'<div class="[contain:strict] target:[--note-background:red]">'} | ${['[contain:strict]', 'target:[--note-background:red]']}
      ${'<div class="[--col2:1fr] [--noteBg:red] [--note_bg:red]">'}     | ${['[--col2:1fr]', '[--noteBg:red]', '[--note_bg:red]']}
    `('finds $candidates in $source', ({ source, candidates }) => {
      expect(extract(source)).toEqual(expect.arrayContaining(candidates));
    });

    it('skips a line with no prefixed class or arbitrary property', () => {
      expect(
        extract("export const issuesPath = (id) => joinPaths('/projects', id, 'issues');"),
      ).toEqual([]);
    });
  });

  it(
    'generates the same CSS as the default extractor, so no class is silently dropped',
    async () => {
      const from = path.resolve(__dirname, '../../../app/assets/stylesheets/tailwind.css');
      const input = readFileSync(from, 'utf8');
      const build = async (config) =>
        (await postcss([tailwindcss(config)]).process(input, { from })).css;

      const withDefaultExtractor = {
        ...tailwindConfig,
        content: { files: tailwindConfig.content.files },
      };

      expect(await build(tailwindConfig)).toBe(await build(withDefaultExtractor));
    },
    60 * 1000,
  );
});
