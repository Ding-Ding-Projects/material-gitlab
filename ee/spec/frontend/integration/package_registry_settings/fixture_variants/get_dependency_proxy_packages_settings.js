import base from 'test_fixtures/graphql/packages_and_registries/settings/integration/get_dependency_proxy_packages_settings.query.graphql.json';
import withSettings from 'test_fixtures/graphql/packages_and_registries/settings/integration/get_dependency_proxy_packages_settings_with_settings.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'getDependencyProxyPackagesSettings',
  variants: {
    BASE: base,
    WITH_SETTINGS: withSettings,
  },
});
