// Recording-only stand-in for the real preload: the window runs the real built renderer, but the
// host calls answer with fixed demo values, so no Docker, network or file system is touched.
const { contextBridge } = require('electron');
const noop = () => () => {};
let settings = { exists: true, value: { hostname: 'gitlab.local', httpPort: 8929, sshPort: 2229, memoryGb: 10, cpus: 4 } };
contextBridge.exposeInMainWorld('host', {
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
