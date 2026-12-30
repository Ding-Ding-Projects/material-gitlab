// The renderer's only door to the main process. Every call is a named, allowlisted request;
// the renderer never sees Node, the file system, or a shell.
import { contextBridge, ipcRenderer } from 'electron';

const listen = (channel: string) => (callback: (payload: unknown) => void) => {
  const handler = (_event: unknown, payload: unknown) => callback(payload);
  ipcRenderer.on(channel, handler);
  return () => ipcRenderer.removeListener(channel, handler);
};

contextBridge.exposeInMainWorld('host', {
  info: () => ipcRenderer.invoke('app:info'),
  run: (action: string, consent: boolean) => ipcRenderer.invoke('host:run', action, consent),
  cancel: () => ipcRenderer.invoke('host:cancel'),
  readSettings: () => ipcRenderer.invoke('settings:read'),
  writeSettings: (value: unknown) => ipcRenderer.invoke('settings:write', value),
  openExternal: (url: string) => ipcRenderer.invoke('open:external', url),
  openWorkDir: () => ipcRenderer.invoke('open:workdir'),
  folderInfo: () => ipcRenderer.invoke('folder:info'),
  pickFolder: () => ipcRenderer.invoke('folder:pick'),
  moveFolder: (target: string | null, mode: 'move' | 'fresh') => ipcRenderer.invoke('folder:move', target, mode),
  onFolderProgress: listen('folder:progress'),
  exportLog: (text: string) => ipcRenderer.invoke('logs:export', text),
  checkUpdate: () => ipcRenderer.invoke('update:check'),
  readVocabulary: () => ipcRenderer.invoke('vocab:read'),
  applyVocabulary: (text: string) => ipcRenderer.invoke('vocab:apply', text),
  clearVocabulary: () => ipcRenderer.invoke('vocab:clear'),
  building: () => ipcRenderer.invoke('update:building'),
  restartToUpdate: () => ipcRenderer.invoke('update:restart'),
  problems: () => ipcRenderer.invoke('problems:state'),
  setProblems: (value: unknown) => ipcRenderer.invoke('problems:set', value),
  problemsSignIn: () => ipcRenderer.invoke('problems:signin'),
  sendProblems: () => ipcRenderer.invoke('problems:send'),
  clearProblems: () => ipcRenderer.invoke('problems:clear'),
  apiSend: (req: unknown, scopes: unknown) => ipcRenderer.invoke('api:send', req, scopes),
  resetState: () => ipcRenderer.invoke('reset:state'),
  resetWant: (on: boolean) => ipcRenderer.invoke('reset:want', on),
  resetEnabled: (on: boolean) => ipcRenderer.invoke('reset:enabled', on),
  resetRefresh: () => ipcRenderer.invoke('reset:refresh'),
  onResetUpdate: listen('reset:update'),
  windowControl: (what: string) => ipcRenderer.send('window:control', what),
  onOutput: listen('host:output'),
  onDone: listen('host:done'),
  onUpdate: listen('update:state'),
  onMaximized: listen('window:maximized'),
});
