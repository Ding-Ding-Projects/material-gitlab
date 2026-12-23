import {
  OPTION_ANY,
  OPTION_CURRENT,
  OPTIONS_NONE_ANY,
} from '~/vue_shared/components/filtered_search_bar/constants';

export const CADENCE_AND_DUE_DATE_DESC = 'CADENCE_AND_DUE_DATE_DESC';

export const ITERATIONS_PER_PAGE = 100;

export const GROUP_BY_LABEL = 'label';
export const GROUP_BY_NONE = 'none';

export const DEFAULT_ITERATIONS = OPTIONS_NONE_ANY.concat(OPTION_CURRENT);
export const DEFAULT_CADENCES = [OPTION_ANY, OPTION_CURRENT];
