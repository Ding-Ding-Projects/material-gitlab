import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import VacuumInformationApp from '~/admin/database_diagnostics/components/vacuum_information_app.vue';
import DbAutovacuumBacklogSection from '~/admin/database_diagnostics/components/db_autovacuum_backlog_section.vue';
import DbVacuumSection from '~/admin/database_diagnostics/components/db_vacuum_section.vue';
import {
  autovacuumBacklogWithoutFinding,
  databaseInformationResults,
  vacuumActivity,
} from '../mock_data';

describe('VacuumInformationApp component', () => {
  let wrapper;

  const findTitle = () => wrapper.find('h2');
  const findSections = () => wrapper.findAllComponents(DbVacuumSection);
  const findBacklogSections = () => wrapper.findAllComponents(DbAutovacuumBacklogSection);

  const createComponent = ({ databaseInformation = databaseInformationResults } = {}) => {
    wrapper = shallowMountExtended(VacuumInformationApp, {
      provide: { databaseInformation },
    });
  };

  beforeEach(() => {
    createComponent();
  });

  it('renders the section title', () => {
    expect(findTitle().text()).toBe('Vacuum information');
  });

  it('renders one vacuum section per database', () => {
    expect(findSections()).toHaveLength(Object.keys(databaseInformationResults.databases).length);
  });

  it('passes the vacuum activity to each section', () => {
    expect(findSections().at(0).props('vacuums')).toEqual(vacuumActivity);
  });

  it('passes activityAvailable through to each section', () => {
    expect(findSections().at(0).props('activityAvailable')).toBe(true);
  });

  describe('when the payload flag is false', () => {
    beforeEach(() => {
      createComponent({
        databaseInformation: {
          databases: { main: { vacuums: [], vacuum_activity_available: false } },
        },
      });
    });

    it('marks activity unavailable', () => {
      expect(findSections().at(0).props('activityAvailable')).toBe(false);
    });
  });

  describe('when the flag is absent', () => {
    beforeEach(() => {
      createComponent({ databaseInformation: { databases: { main: {} } } });
    });

    it('defaults activityAvailable to true', () => {
      expect(findSections().at(0).props('activityAvailable')).toBe(true);
    });
  });

  describe('when a database has no vacuum data', () => {
    beforeEach(() => {
      createComponent({ databaseInformation: { databases: { main: {} } } });
    });

    it('falls back to an empty array', () => {
      expect(findSections().at(0).props('vacuums')).toEqual([]);
    });
  });

  it('passes the autovacuum backlog to its section', () => {
    expect(findBacklogSections()).toHaveLength(1);
    expect(findBacklogSections().at(0).props('autovacuumBacklog')).toEqual(
      autovacuumBacklogWithoutFinding,
    );
  });

  it('passes the running vacuums to the backlog section', () => {
    expect(findBacklogSections().at(0).props('runningVacuums')).toEqual(vacuumActivity);
  });

  describe('when a database has no backlog data', () => {
    beforeEach(() => {
      createComponent({ databaseInformation: { databases: { main: {} } } });
    });

    it('omits the backlog section', () => {
      expect(findBacklogSections()).toHaveLength(0);
    });
  });
});
