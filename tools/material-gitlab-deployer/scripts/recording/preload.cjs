// Recording-only stand-in for the real preload: the window runs the real built renderer, but the
// host calls answer with fixed demo values, so no Docker, network or file system is touched.
const { contextBridge } = require('electron');
const noop = () => () => {};
let settings = { exists: true, value: { hostname: 'gitlab.local', httpPort: 8929, sshPort: 2229, memoryGb: 10, cpus: 4 } };
const H = 3600000; const now = Date.now();
const demoReset = { enabled: true, error: '', readAt: now - 2 * 60000, nextAt: now + 3 * 60000, source: 'https://codex-reset.com/',
  forecast: { chance24: 18, chance48: 34, confidence: 'medium', lastResetAt: now - 52 * H, updatedAt: now - 3 * 60000 },
  events: [
    { id: 'd1', at: now - 52 * H, kind: 'reset', state: 'announced', summary: 'Limits reset for every plan (demo event).', url: null },
    { id: 'd2', at: now - 70 * H, kind: 'boost', state: 'announced', summary: 'Higher limits for the weekend (demo event).', url: null },
    { id: 'd3', at: now - 96 * H, kind: 'banked', state: 'announced', summary: 'A reset is banked for later (demo event).', url: null },
    { id: 'd4', at: now - 120 * H, kind: 'credits', state: 'announced', summary: 'Credits added to paid plans (demo event).', url: null },
  ] };
contextBridge.exposeInMainWorld('host', {
  resetState: async () => demoReset, resetWant: async () => demoReset, resetEnabled: async () => demoReset, resetRefresh: async () => demoReset, onResetUpdate: noop,
  problems: async () => ({ enabled: false, repo: null, count: 0, preview: null, next: 0, lastSentAt: 0, lastError: '', ghReady: false }),
  apiSend: async () => ({ ok: true, status: 200, statusText: 'OK', ms: 42, size: 18, truncated: false, headers: [['content-type', 'application/json']], body: '{"version":"19.8"}', url: 'http://localhost', missing: [] }),
  info: async () => ({ version: 'demo', platform: 'win32', workDir: 'C:\\Users\\demo\\AppData\\Local\\MaterialGitLabHost', hasEnv: true, running: null, update: { state: 'current' } }),
  run: async (action) => { await new Promise((r) => setTimeout(r, 900)); return action === 'health' ? { ok: true, health: { docker: 'running', container: 'running (healthy)', address: 'http://gitlab.local:8929' } } : { ok: true, code: 0 }; },
  cancel: async () => true,
  readSettings: async () => settings,
  writeSettings: async (value) => { settings = { exists: true, value }; return { ok: true }; },
  openExternal: async () => true,
  openWorkDir: async () => '',
  folderInfo: async () => ({ current: 'C:\\Users\\demo\\AppData\\Local\\MaterialGitLabHost', default: 'C:\\Users\\demo\\AppData\\Local\\MaterialGitLabHost', profile: 'C:\\Users\\demo\\AppData\\Roaming\\Material GitLab Host' }),
  pickFolder: async () => null,
  moveFolder: async () => ({ ok: false, error: 'same' }),
  onFolderProgress: noop,
  exportLog: async () => true,
  checkUpdate: async () => ({ state: 'current' }),
  building: async () => ({ state: 'building', run: 160, sha: '5df176d8e000', title: 'Fix the red Pages build', startedAt: new Date(Date.now() - 6 * 60000).toISOString(), url: 'https://github.com/Ding-Ding-Projects/material-gitlab/actions', estimateMinutes: 15, done: 9, total: 22,
    jobs: [{ name: 'windows-release', state: 'running', url: 'https://github.com/Ding-Ding-Projects/material-gitlab/actions', done: 9, total: 22, steps: [
      { name: 'Check out the exact triggering commit', state: 'done', url: '' }, { name: 'Check that the local release script parses', state: 'done', url: '' },
      { name: 'Build both Windows application installers and portable executables', state: 'running', url: '' }, { name: 'Publish one unique non-draft release', state: 'waiting', url: '' }] }], failedAt: null }),
  readVocabulary: async () => null,
  applyVocabulary: async () => ({ ok: false, error: 'demo' }),
  clearVocabulary: async () => true,
  restartToUpdate: async () => true,
  windowControl: () => {},
  onOutput: noop, onDone: noop, onUpdate: noop, onMaximized: noop,
});
