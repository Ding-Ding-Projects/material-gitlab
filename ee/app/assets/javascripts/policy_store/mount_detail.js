import App from './components/detail/app.vue';
import { mountPolicyStoreEntry } from './mount_entry';

export const mount = (el, mountProps) =>
  mountPolicyStoreEntry(el, mountProps, { name: 'PolicyStoreDetailRoot', component: App });
