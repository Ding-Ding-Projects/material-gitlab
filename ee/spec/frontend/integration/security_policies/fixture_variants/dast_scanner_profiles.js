import { defineFixtureVariants, setFixtureData } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/dast_scanner_profiles.query.graphql.json';

export const SECOND_SCANNER_PROFILE_NAME = 'Second scanner profile';

const NODES_PATH = 'project.scannerProfiles.nodes';
const [recordedProfile] = base.data.project.scannerProfiles.nodes;

// A copy of the recorded node keeps every other field in the shape the backend returned.
const secondProfile = {
  ...recordedProfile,
  id: 'gid://gitlab/DastScannerProfile/10840001',
  profileName: SECOND_SCANNER_PROFILE_NAME,
  referencedInSecurityPolicies: [],
};

export default defineFixtureVariants({
  query: 'DastScannerProfiles',
  variants: {
    BASE: base,
    TWO_PROFILES: setFixtureData(base, { path: NODES_PATH }, [recordedProfile, secondProfile]),
  },
});
