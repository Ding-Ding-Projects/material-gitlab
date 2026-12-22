// Recording-only stand-in for the real preload: the real built renderer runs, but the bridge
// answers with fixed demo values, so no network or local GitLab is touched.
const { contextBridge } = require('electron');
const ready = () => ({ state: 'ready', checkedAt: new Date().toISOString(), status: 200 });
contextBridge.exposeInMainWorld('gitlabInstant', Object.freeze({
  version: 1,
  getConfig: async () => ({ origin: 'http://127.0.0.1:8929', readinessPath: '/-/readiness' }),
  setConfig: async (value) => value,
  checkReadiness: async () => { await new Promise((r) => setTimeout(r, 700)); return ready(); },
  openVerifiedInstance: async () => ({ opened: true, origin: 'http://127.0.0.1:8929', readiness: ready() }),
}));
