import App from './components/editor/app.vue';
import { mountPolicyStoreEntry } from './mount_entry';

export const mount = (el, mountProps) =>
  mountPolicyStoreEntry(el, mountProps, { name: 'PolicyStoreEditorRoot', component: App });
