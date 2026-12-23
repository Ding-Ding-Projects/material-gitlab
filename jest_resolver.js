const fs = require('fs');

// Wrap jest default resolver to detect missing frontend fixtures.
module.exports = (request, options) => {
  try {
    // Strip Rspack and Vite import queries; the resolved file is handled by the normal
    // transform pipeline (e.g. workers, raw text, static assets).
    // Lit's browser build is required when exercising real custom elements in jsdom.
    // Keep every unrelated package's existing export conditions unchanged.
    const resolveOptions = /^(?:lit(?:-html|-element)?(?:\/|$)|@lit(?:-labs)?\/)/.test(request)
      ? { ...options, conditions: ['browser', 'require', 'default'] }
      : options;
    return options.defaultResolver(request.replace(/\?(worker|raw|url)$/, ''), resolveOptions);
  } catch (e) {
    if (request.match(/tmp\/tests\/frontend\/fixtures/) && !fs.existsSync(request)) {
      console.error(
        '\x1b[1m\x1b[41m\x1b[30m %s \x1b[0m %s',
        '!',
        `Fixture file ${request} does not exist. Did you run bin/rake frontend:fixtures? You can also download fixtures from the gitlab-org/gitlab package registry. See the Fixtures docs for more info.`,
      );
    }
    throw e;
  }
};
