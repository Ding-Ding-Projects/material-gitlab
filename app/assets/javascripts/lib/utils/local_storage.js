import {
  getStorageValue as packageGetStorageValue,
  saveStorageValue as packageSaveStorageValue,
} from '@gitlab/frontend-utils';

export {
  getSessionStorageValue,
  removeSessionStorageValue,
  removeStorageValue,
  saveSessionStorageValue,
} from '@gitlab/frontend-utils';

// Plain exports rather than `export ... from`, so specs can `jest.spyOn` them.
export const getStorageValue = packageGetStorageValue;
export const saveStorageValue = packageSaveStorageValue;
