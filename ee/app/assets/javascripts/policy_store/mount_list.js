import App from './components/list/app.vue';
import { mountPolicyStoreEntry } from './mount_entry';

export const mount = (el, mountProps) =>
  mountPolicyStoreEntry(el, mountProps, { name: 'PolicyStoreListRoot', component: App });
