import base from 'test_fixtures/graphql/packages_and_registries/settings/integration/update_dependency_proxy_packages_settings.mutation.graphql.json';
import passwordBlank from 'test_fixtures/graphql/packages_and_registries/settings/integration/update_dependency_proxy_packages_settings_password_blank.mutation.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'updateDependencyProxyPackagesSettings',
  variants: {
    BASE: base,
    PASSWORD_BLANK: passwordBlank,
  },
});
