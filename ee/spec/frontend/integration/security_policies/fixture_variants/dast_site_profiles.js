import { defineFixtureVariants, setFixtureData } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/dast_site_profiles.query.graphql.json';

export const SECOND_SITE_PROFILE_NAME = 'Second site profile';

const NODES_PATH = 'project.siteProfiles.nodes';
const [recordedProfile] = base.data.project.siteProfiles.nodes;

// A copy of the recorded node keeps every other field in the shape the backend returned.
const secondProfile = {
  ...recordedProfile,
  id: 'gid://gitlab/DastSiteProfile/10840001',
  profileName: SECOND_SITE_PROFILE_NAME,
  referencedInSecurityPolicies: [],
};

export default defineFixtureVariants({
  query: 'DastSiteProfiles',
  variants: {
    BASE: base,
    TWO_PROFILES: setFixtureData(base, { path: NODES_PATH }, [recordedProfile, secondProfile]),
  },
});
