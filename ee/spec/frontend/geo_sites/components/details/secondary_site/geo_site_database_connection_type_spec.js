import { GlPopover } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import GeoSiteDatabaseConnectionType from 'ee/geo_sites/components/details/secondary_site/geo_site_database_connection_type.vue';
import { MOCK_SECONDARY_SITE } from 'ee_jest/geo_sites/mock_data';
import HelpIcon from '~/vue_shared/components/help_icon/help_icon.vue';

describe('GeoSiteDatabaseConnectionType', () => {
  let wrapper;

  const defaultProps = {
    site: MOCK_SECONDARY_SITE,
  };

  const createComponent = (props) => {
    wrapper = shallowMountExtended(GeoSiteDatabaseConnectionType, {
      propsData: {
        ...defaultProps,
        ...props,
      },
    });
  };

  const findDatabaseConnectionTypeText = () =>
    wrapper.findByTestId('database-connection-type-text');
  const findHelpIcon = () => wrapper.findComponent(HelpIcon);
  const findGlPopover = () => wrapper.findComponent(GlPopover);

  describe('template', () => {
    describe('always', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders the database connection type text', () => {
        expect(findDatabaseConnectionTypeText().exists()).toBe(true);
      });

      it('renders the question icon correctly', () => {
        expect(findHelpIcon().exists()).toBe(true);
      });

      it('renders the GlPopover always', () => {
        expect(findGlPopover().exists()).toBe(true);
        expect(findGlPopover().props().target()).toBe(findHelpIcon().element);
      });
    });

    describe.each`
      logicalReplicationEnabled | dbReplicationLagSeconds | text
      ${undefined}              | ${null}                 | ${'Streaming replication'}
      ${undefined}              | ${12}                   | ${'Streaming replication'}
      ${false}                  | ${null}                 | ${'Streaming replication'}
      ${false}                  | ${0}                    | ${'Streaming replication'}
      ${true}                   | ${null}                 | ${'Logical replication'}
      ${true}                   | ${0}                    | ${'Logical replication'}
    `(`conditionally`, ({ logicalReplicationEnabled, dbReplicationLagSeconds, text }) => {
      beforeEach(() => {
        createComponent({ site: { logicalReplicationEnabled, dbReplicationLagSeconds } });
      });

      describe(`when logicalReplicationEnabled is ${logicalReplicationEnabled} and replication lag is ${dbReplicationLagSeconds}`, () => {
        it(`renders the db connection type text correctly`, () => {
          expect(findDatabaseConnectionTypeText().text()).toBe(text);
        });
      });
    });
  });
});
