import { app, BrowserWindow } from 'electron';
import { spawn, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { basename, dirname, join, resolve } from 'node:path';
import { LAUNCHER_DIR_NAME, addToPath, launcherScript, removeFromPath } from './main/pathLauncher';
import { registerPrivilegedBridge } from './main/bridge';
// ---- Command on PATH (install, update, uninstall) ------------------------------------------
// The user PATH is read and written raw (no %VAR% expansion) so other entries keep their exact form.
// null means it could not be read, and then nothing is written.
function userPath(): string | null {
  const r = spawnSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', "$k = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment'); if ($k) { [Console]::Out.Write($k.GetValue('Path', '', 'DoNotExpandEnvironmentNames')) }"], { encoding: 'utf8', windowsHide: true });
  return r.status === 0 && !r.error ? (r.stdout ?? '').replace(/\r?\n$/, '') : null;
}
function setUserPath(value: string): void {
  // The value travels in an environment variable, never inside the command text. Setting and
  // clearing a throwaway user variable afterwards tells open Explorer windows to reload PATH.
  spawnSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', "$k = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Environment'); $k.SetValue('Path', $env:MG_NEW_PATH, 'ExpandString'); [Environment]::SetEnvironmentVariable('MaterialGitLabPathRefresh', '1', 'User'); [Environment]::SetEnvironmentVariable('MaterialGitLabPathRefresh', $null, 'User')"], { env: { ...process.env, MG_NEW_PATH: value }, windowsHide: true });
}
function syncCommandOnPath(flag: string, command: string, updateExe: string, exe: string): void {
  try {
    const dir = join(process.env.LOCALAPPDATA ?? app.getPath('appData'), LAUNCHER_DIR_NAME);
    const file = join(dir, `${command}.cmd`);
    if (flag === '--squirrel-uninstall') {
      rmSync(file, { force: true });
      const left = existsSync(dir) ? readdirSync(dir).filter((f) => f.endsWith('.cmd')) : [];
      if (!left.length) { const before = userPath(); if (before !== null) { const after = removeFromPath(before, dir); if (after !== before) setUserPath(after); } }
      return;
    }
    mkdirSync(dir, { recursive: true });
    writeFileSync(file, launcherScript(updateExe, exe));
    const before = userPath();
    if (before === null) return;
    const after = addToPath(before, dir);
    if (after !== before) setUserPath(after);
  } catch {
    /* The command on PATH is a convenience; installation still succeeds. */
  }
}

// ---- Squirrel install events -------------------------------------------------------------
// Squirrel launches the app with these flags during install, update and uninstall: make or
// remove the shortcuts and the command on PATH, then quit without opening a window.
function handleSquirrelEvent(): boolean {
  if (process.platform !== 'win32') return false;
  const flag = process.argv[1];
  if (!flag || !flag.startsWith('--squirrel-')) return false;
  const updateExe = resolve(dirname(process.execPath), '..', 'Update.exe');
  const exe = basename(process.execPath);
  const run = (args: string[]) => {
    try { spawn(updateExe, args, { detached: true, stdio: 'ignore', windowsHide: true }).unref(); } catch { /* shortcuts are a convenience */ }
  };
  if (flag === '--squirrel-install' || flag === '--squirrel-updated') run(['--createShortcut', exe]);
  else if (flag === '--squirrel-uninstall') run(['--removeShortcut', exe]);
  if (flag === '--squirrel-install' || flag === '--squirrel-updated' || flag === '--squirrel-uninstall') syncCommandOnPath(flag, 'gitlab-instant', updateExe, exe);
  setTimeout(() => app.quit(), 1000);
  return true;
}
const squirrelEvent = handleSquirrelEvent();

function createOnboardingWindow(): BrowserWindow {
  const window = new BrowserWindow({
    width: 1180,
    height: 780,
    minWidth: 860,
    minHeight: 620,
    webPreferences: {
      preload: join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
    },
  });
  void window.loadFile(join(__dirname, 'renderer', 'index.html'));
  return window;
}

if (!squirrelEvent) app.whenReady().then(() => {
  registerPrivilegedBridge();
  createOnboardingWindow();
  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) createOnboardingWindow();
  });
});

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') app.quit();
});
