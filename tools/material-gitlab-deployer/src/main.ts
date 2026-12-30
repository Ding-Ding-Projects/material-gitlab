// Material GitLab Host: a one-click Windows host for the Material GitLab Docker container.
//
// The window never runs arbitrary commands. It can ask for exactly the host.ps1 commands in
// HOST_ACTIONS, read and write five validated .env settings, open the instance address, and
// check the unsigned Squirrel release feed. Nothing here prints or stores a password or token.
import { app, BrowserWindow, ipcMain, shell, dialog } from 'electron';
import { spawn, spawnSync, type ChildProcess } from 'node:child_process';
import { createHash } from 'node:crypto';
import { createWriteStream, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { cp, mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { basename, dirname, isAbsolute, join, relative, resolve } from 'node:path';
import { HOST_ACTIONS, isHostAction, parseHealth, safeExternalUrl, type HostAction } from './core/actions';
import { readSettings, validateSettings, writeSettings } from './core/envFile';
import { isNewer, parseReleases, versionOf } from './core/releases';
import { validateVocabulary } from './core/vocabulary';
import { LAUNCHER_DIR_NAME, addToPath, launcherScript, removeFromPath } from './core/pathLauncher';
import { addRecord, batchPath, makeBatch, nextAttempt, sendBlockers, type ProblemRecord, type RepoCheck } from './core/problemLog';
import { prepare, type ApiRequest, type Scopes } from './core/apiRunner';
import { FORECAST_URL, TIMELINE_URL, MIN_INTERVAL, nextReadAt, parseForecast, parseTimeline, retryAfterMs, type Event as ResetEvent, type Forecast } from './core/resetMeter';
import { RUNS_API, classifyActionsError, jobsApi, pickBuilding, summarize, type Building } from './core/building';

const RELEASES_API = 'https://api.github.com/repos/Ding-Ding-Projects/material-gitlab/releases?per_page=30';
const RELEASE_PREFIX = 'material-gitlab-deployer-';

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
// Squirrel launches the app with these flags during install, update and uninstall. Shortcuts
// go through Update.exe; the app then quits without opening a window.
function handleSquirrelEvent(): boolean {
  if (process.platform !== 'win32') return false;
  const flag = process.argv[1];
  if (!flag || !flag.startsWith('--squirrel-')) return false;
  const updateExe = resolve(dirname(process.execPath), '..', 'Update.exe');
  const exe = basename(process.execPath);
  const run = (args: string[]) => {
    try {
      spawn(updateExe, args, { detached: true, stdio: 'ignore', windowsHide: true }).unref();
    } catch {
      /* Shortcuts are a convenience; installation still succeeds. */
    }
  };
  if (flag === '--squirrel-install' || flag === '--squirrel-updated') run(['--createShortcut', exe]);
  else if (flag === '--squirrel-uninstall') run(['--removeShortcut', exe]);
  if (flag === '--squirrel-install' || flag === '--squirrel-updated' || flag === '--squirrel-uninstall') syncCommandOnPath(flag, 'material-gitlab-host', updateExe, exe);
  setTimeout(() => app.quit(), 1000);
  return true;
}

if (handleSquirrelEvent()) {
  // Nothing else runs during a Squirrel event.
} else if (!app.requestSingleInstanceLock()) {
  app.quit();
} else {
  start();
}

// ---- Host files ----------------------------------------------------------------------------
// The packaged app carries deploy\windows, deploy\docker and docker-compose.yml. They are
// copied to %LOCALAPPDATA%\MaterialGitLabHost on every launch so an update brings new scripts,
// while .env (the user's settings) is never copied over or removed.
function bundledHostDir(): string {
  return app.isPackaged ? join(process.resourcesPath, 'host') : resolve(__dirname, '..', '..', '..');
}

// The save folder (.env and compose files) can be moved in Settings. A small pointer file in the
// profile folder records the choice; without it the default below is used.
function defaultWorkDir(): string {
  const base = process.env.LOCALAPPDATA || app.getPath('userData');
  return join(base, 'MaterialGitLabHost');
}
const pointerPath = () => join(app.getPath('userData'), 'save-folder.json');
let workDirCache: string | null = null;
function workDir(): string {
  if (workDirCache) return workDirCache;
  try {
    const chosen = JSON.parse(readFileSync(pointerPath(), 'utf8')).folder;
    workDirCache = typeof chosen === 'string' && isAbsolute(chosen) && existsSync(chosen) ? chosen : defaultWorkDir();
  } catch { workDirCache = defaultWorkDir(); }
  return workDirCache;
}

async function syncHostFiles(): Promise<string> {
  const source = bundledHostDir();
  const target = workDir();
  await mkdir(join(target, 'deploy'), { recursive: true });
  await cp(join(source, 'docker-compose.yml'), join(target, 'docker-compose.yml'));
  for (const part of ['windows', 'docker']) {
    const to = join(target, 'deploy', part);
    await rm(to, { recursive: true, force: true });
    await cp(join(source, 'deploy', part), to, {
      recursive: true,
      filter: (path) => !/[\\/]packages[\\/].+\.deb$/i.test(path),
    });
  }
  return target;
}

// ---- Running host.ps1 ---------------------------------------------------------------------
let running: { action: HostAction; child: ChildProcess } | null = null;

function runHost(window: BrowserWindow, action: HostAction, consent: boolean): Promise<{ code: number; output: string }> {
  return new Promise((done) => {
    const root = workDir();
    const script = join(root, 'deploy', 'windows', 'host.ps1');
    const env: NodeJS.ProcessEnv = {
      ...process.env,
      MATERIAL_GITLAB_HOST_ROOT: root,
      // Pinned to the original folder's name, so volumes survive a save-folder move.
      MATERIAL_GITLAB_PROJECT: 'materialgitlabhost',
      MATERIAL_GITLAB_NO_BROWSER: '1',
      SILENT: consent ? '' : '1',
    };
    if (consent) env.MATERIAL_GITLAB_ASSUME_YES = '1';
    else delete env.MATERIAL_GITLAB_ASSUME_YES;
    const child = spawn(
      'powershell.exe',
      ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', script, HOST_ACTIONS[action]],
      { cwd: root, env, windowsHide: true },
    );
    running = { action, child };
    let output = '';
    const send = (chunk: Buffer) => {
      const text = chunk.toString('utf8');
      output += text;
      if (!window.isDestroyed()) window.webContents.send('host:output', { action, text });
    };
    child.stdout.on('data', send);
    child.stderr.on('data', send);
    child.on('error', (error) => {
      send(Buffer.from(`\nCould not start PowerShell: ${error.message}\n`));
    });
    child.on('close', (code) => {
      running = null;
      const result = { code: code ?? 1, output };
      if (!window.isDestroyed()) window.webContents.send('host:done', { action, code: result.code });
      done(result);
    });
  });
}

// ---- Updates -------------------------------------------------------------------------------
// Downloads the published RELEASES index and full package, checks the SHA-1 the index names,
// then lets Squirrel's Update.exe apply it. The installer and packages are unsigned; the window
// says so plainly and only offers a restart once the package hash matched.
type UpdateState =
  | { state: 'idle' | 'checking' | 'current' | 'unavailable'; detail?: string }
  | { state: 'ready'; version: string };
let updateState: UpdateState = { state: 'idle' };

async function fetchBuffer(url: string, timeoutMs = 30000): Promise<Buffer> {
  const response = await fetch(url, { redirect: 'follow', signal: AbortSignal.timeout(timeoutMs) });
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  return Buffer.from(await response.arrayBuffer());
}

// The repository publishes several kinds of release (Omnibus packages, Windows apps), so the
// newest release is not necessarily one that carries this app. Find the newest that does.
type ReleaseAsset = { name: string; browser_download_url: string };
async function findFeed(): Promise<Map<string, string> | null> {
  const releases = JSON.parse((await fetchBuffer(RELEASES_API)).toString('utf8')) as Array<{
    draft: boolean;
    prerelease: boolean;
    assets: ReleaseAsset[];
  }>;
  for (const release of releases) {
    if (release.draft || release.prerelease) continue;
    const assets = new Map(release.assets.map((asset) => [asset.name, asset.browser_download_url]));
    if (assets.has(`${RELEASE_PREFIX}RELEASES`)) return assets;
  }
  return null;
}

async function checkForUpdate(window: BrowserWindow | null): Promise<UpdateState> {
  const report = (next: UpdateState) => {
    updateState = next;
    if (window && !window.isDestroyed()) window.webContents.send('update:state', next);
    return next;
  };
  if (!app.isPackaged || process.platform !== 'win32') return report({ state: 'unavailable', detail: 'dev' });
  report({ state: 'checking' });
  try {
    const feed = await findFeed();
    if (!feed) return report({ state: 'unavailable', detail: 'feed' });
    const index = parseReleases((await fetchBuffer(feed.get(`${RELEASE_PREFIX}RELEASES`) as string)).toString('utf8'));
    const full = index.filter((entry) => /-full\.nupkg$/.test(entry.file)).pop();
    const version = full && versionOf(full.file);
    if (!full || !version) return report({ state: 'unavailable', detail: 'feed' });
    if (!isNewer(version, app.getVersion())) return report({ state: 'current' });
    const dir = join(app.getPath('temp'), 'material-gitlab-host-update');
    await rm(dir, { recursive: true, force: true });
    await mkdir(dir, { recursive: true });
    const pkgUrl = feed.get(`${RELEASE_PREFIX}${full.file}`);
    if (!pkgUrl) return report({ state: 'unavailable', detail: 'feed' });
    const pkg = await fetchBuffer(pkgUrl, 10 * 60 * 1000);
    const sha1 = createHash('sha1').update(pkg).digest('hex').toUpperCase();
    if (sha1 !== full.sha1 || pkg.length !== full.size) return report({ state: 'unavailable', detail: 'hash' });
    await writeFile(join(dir, full.file), pkg);
    await writeFile(join(dir, 'RELEASES'), `${full.sha1} ${full.file} ${full.size}\r\n`);
    const updateExe = resolve(dirname(process.execPath), '..', 'Update.exe');
    const result = spawnSync(updateExe, ['--update', dir], { windowsHide: true });
    if (result.status !== 0) return report({ state: 'unavailable', detail: 'apply' });
    return report({ state: 'ready', version });
  } catch {
    return report({ state: 'unavailable', detail: 'network' });
  }
}

// ---- Update coming soon --------------------------------------------------------------------
// Public GitHub Actions data for the Windows release workflow; nothing is downloaded or installed.
async function checkBuilding(): Promise<Building> {
  try {
    const response = await fetch(RUNS_API, { signal: AbortSignal.timeout(15000) });
    const body = await response.text();
    if (!response.ok) return classifyActionsError(response.status, body, 'Checking GitHub Actions for a newer Windows build') ?? { state: 'unknown', reason: `http ${response.status}` };
    const runs = JSON.parse(body).workflow_runs ?? [];
    // Any run still going is newer than the installed build, which came from a finished run.
    const live = pickBuilding(runs, '');
    if (!live) return { state: 'none' };
    const jobs = JSON.parse((await fetchBuffer(jobsApi(live.id), 15000)).toString('utf8')).jobs ?? [];
    return summarize(live, jobs, runs);
  } catch {
    return { state: 'unknown', reason: 'network' };
  }
}

// ---- Window --------------------------------------------------------------------------------
function createWindow(): BrowserWindow {
  const window = new BrowserWindow({
    width: 1240,
    height: 820,
    minWidth: 760,
    minHeight: 560,
    frame: false,
    titleBarStyle: 'hidden',
    backgroundColor: '#fbf6ee',
    show: false,
    icon: join(__dirname, 'renderer', 'icon.png'),
    webPreferences: {
      preload: join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true,
    },
  });
  window.once('ready-to-show', () => window.show());
  window.webContents.setWindowOpenHandler(({ url }) => {
    const safe = safeExternalUrl(url);
    if (safe) void shell.openExternal(safe);
    return { action: 'deny' };
  });
  window.webContents.on('will-navigate', (event) => event.preventDefault());
  const sendMax = () => window.webContents.send('window:maximized', window.isMaximized());
  window.on('maximize', sendMax);
  window.on('unmaximize', sendMax);
  void window.loadFile(join(__dirname, 'renderer', 'index.html'));
  return window;
}

function registerIpc(getWindow: () => BrowserWindow | null): void {
  const envPath = () => join(workDir(), '.env');

  ipcMain.handle('app:info', () => ({
    version: app.getVersion(),
    platform: process.platform,
    workDir: workDir(),
    hasEnv: existsSync(envPath()),
    running: running?.action ?? null,
    update: updateState,
  }));

  ipcMain.handle('host:run', async (_event, action: unknown, consent: unknown) => {
    const window = getWindow();
    if (!window) return { ok: false, error: 'window' };
    if (!isHostAction(action)) return { ok: false, error: 'action' };
    if (process.platform !== 'win32') return { ok: false, error: 'platform' };
    if (running) return { ok: false, error: 'busy' };
    const result = await runHost(window, action, consent === true);
    if (result.code !== 0) recordProblem('host-action', `${action}:${result.code}`);
    const health = action === 'health' ? parseHealth(result.output) : undefined;
    return { ok: result.code === 0, code: result.code, health };
  });

  ipcMain.handle('host:cancel', () => {
    if (!running) return false;
    // Stops the PowerShell process tree. Docker keeps whatever state it already reached;
    // nothing is deleted.
    spawnSync('taskkill', ['/PID', String(running.child.pid), '/T', '/F'], { windowsHide: true });
    return true;
  });

  // Personal vocabulary lives only in this app's own data folder.
  const vocabPath = () => join(app.getPath('userData'), 'personal-vocabulary.json');
  ipcMain.handle('vocab:read', async () => {
    try { const r = validateVocabulary(await readFile(vocabPath(), 'utf8')); return r.ok ? r : null; } catch { return null; }
  });
  ipcMain.handle('vocab:apply', async (_event, text: unknown) => {
    if (typeof text !== 'string') return { ok: false, error: 'Choose a JSON file.' };
    const r = validateVocabulary(text);
    if (!r.ok) return r;
    await mkdir(app.getPath('userData'), { recursive: true });
    await writeFile(vocabPath(), JSON.stringify(r.vocabulary), 'utf8');
    return r;
  });
  ipcMain.handle('vocab:clear', async () => { await rm(vocabPath(), { force: true }); return true; });

  // ---- Private problem log: off until the person turns it on and names a private repository ----
  ipcMain.handle('problems:state', async () => problemState());
  ipcMain.handle('problems:set', async (_event, input: unknown) => {
    const v = (input ?? {}) as { enabled?: unknown; owner?: unknown; name?: unknown };
    const log = readProblems();
    if (typeof v.owner === 'string' && typeof v.name === 'string') {
      const owner = v.owner.trim(); const name = v.name.trim();
      if (!/^[A-Za-z0-9-]{1,39}$/.test(owner) || !/^[A-Za-z0-9._-]{1,100}$/.test(name)) return { ok: false, error: 'bad-name' };
      const check = repoCheck(owner, name);
      if (!check) return { ok: false, error: 'gh-unavailable' };
      if (!check.private) return { ok: false, error: 'repo-public' };
      if (!check.push) return { ok: false, error: 'no-write-access' };
      log.repo = { login: check.login, id: check.id, owner: check.owner, name: check.name };
    }
    if (typeof v.enabled === 'boolean') {
      if (v.enabled && !log.repo) return { ok: false, error: 'no-repo' };
      log.enabled = v.enabled;
    }
    writeProblems(log);
    return { ok: true, state: problemState() };
  });
  ipcMain.handle('problems:signin', () => {
    if (process.platform !== 'win32') return false;
    spawn('cmd.exe', ['/c', 'start', '"GitHub CLI sign-in"', 'cmd.exe', '/k', 'gh auth login --web --git-protocol https'], { detached: true, stdio: 'ignore', windowsHide: false }).unref();
    return true;
  });
  ipcMain.handle('problems:send', async () => sendProblems(true));
  ipcMain.handle('problems:clear', () => { const log = readProblems(); log.records = []; writeProblems(log); return problemState(); });
  setInterval(() => { void sendProblems(false); }, 10 * 60 * 1000).unref?.();

  // ---- API runner: the request is checked and sent here, never from the page itself ----------
  ipcMain.handle('api:send', async (_event, req: unknown, scopes: unknown) => {
    const prepared = prepare(req as ApiRequest, (scopes ?? {}) as Scopes);
    if (!prepared.ok) return prepared;
    const started = Date.now();
    const abort = new AbortController();
    const timer = setTimeout(() => abort.abort(), 30000);
    try {
      const res = await fetch(prepared.url, { method: prepared.method, headers: prepared.headers, body: prepared.body, signal: abort.signal, redirect: 'follow' });
      const buf = Buffer.from(await res.arrayBuffer());
      const limit = 5 * 1024 * 1024;
      const headers: Array<[string, string]> = [];
      res.headers.forEach((v, k) => headers.push([k, v]));
      return { ok: true, status: res.status, statusText: res.statusText, ms: Date.now() - started, size: buf.length, truncated: buf.length > limit, headers, body: buf.subarray(0, limit).toString('utf8'), url: prepared.url, missing: prepared.missing };
    } catch (e) {
      return { ok: false, error: abort.signal.aborted ? 'timeout' : String((e as Error).message || e).slice(0, 200), missing: prepared.missing };
    } finally { clearTimeout(timer); }
  });

  // ---- Codex reset meter: one reader for every window, at most once a minute per address ------
  ipcMain.handle('reset:state', () => resetState());
  ipcMain.handle('reset:want', (_event, on: unknown) => { resetWanted = on === true; if (resetWanted) scheduleReset(0); return resetState(); });
  ipcMain.handle('reset:enabled', (_event, on: unknown) => { const c = readResetCache(); c.enabled = on !== false; writeResetCache(c); if (c.enabled) scheduleReset(0); return resetState(); });
  ipcMain.handle('reset:refresh', async () => { await readReset(true); return resetState(); });

  ipcMain.handle('settings:read', async () => {
    if (!existsSync(envPath())) return { exists: false };
    return { exists: true, value: readSettings(await readFile(envPath(), 'utf8')) };
  });

  ipcMain.handle('settings:write', async (_event, input: unknown) => {
    const checked = validateSettings(input);
    if (!checked.ok) return checked;
    if (!existsSync(envPath())) return { ok: false, errors: ['noEnv'] };
    const before = await readFile(envPath(), 'utf8');
    await writeFile(envPath(), writeSettings(before, checked.value), 'utf8');
    return { ok: true };
  });

  ipcMain.handle('open:external', (_event, url: unknown) => {
    const safe = safeExternalUrl(url);
    if (!safe) return false;
    void shell.openExternal(safe);
    return true;
  });

  // ---- Save folder choice --------------------------------------------------------------------
  ipcMain.handle('folder:info', () => ({ current: workDir(), default: defaultWorkDir(), profile: app.getPath('userData') }));
  ipcMain.handle('folder:pick', async () => {
    const window = getWindow();
    const result = window ? await dialog.showOpenDialog(window, { properties: ['openDirectory', 'createDirectory'] }) : { canceled: true, filePaths: [] };
    return result.canceled ? null : result.filePaths[0] ?? null;
  });
  ipcMain.handle('folder:move', async (_event, target: unknown, mode: unknown) => {
    if (running) return { ok: false, error: 'busy' };
    const to = typeof target === 'string' && target ? resolve(target) : defaultWorkDir();
    const from = workDir();
    if (!isAbsolute(to)) return { ok: false, error: 'not-absolute' };
    if (to === from) return { ok: false, error: 'same' };
    const inside = (a: string, b: string) => { const r = relative(b, a); return r === '' || (!r.startsWith('..') && !isAbsolute(r)); };
    if (inside(to, from) || inside(from, to)) return { ok: false, error: 'nested' };
    if (app.isPackaged && inside(to, dirname(process.execPath))) return { ok: false, error: 'install-folder' };
    try {
      await mkdir(to, { recursive: true });
      const probe = join(to, '.material-gitlab-write-test');
      await writeFile(probe, 'ok'); await rm(probe, { force: true });
      if (readdirSync(to).some((f) => !f.startsWith('.')) && !existsSync(join(to, 'docker-compose.yml'))) return { ok: false, error: 'not-empty' };
      const window = getWindow();
      if (mode !== 'fresh' && existsSync(from)) {
        const files: string[] = [];
        const walk = (dir: string) => { for (const e of readdirSync(dir, { withFileTypes: true })) { const p = join(dir, e.name); if (e.isDirectory()) walk(p); else files.push(p); } };
        walk(from);
        let done = 0;
        for (const f of files) {
          const dest = join(to, relative(from, f));
          await mkdir(dirname(dest), { recursive: true });
          await cp(f, dest);
          done += 1;
          window?.webContents.send('folder:progress', { done, total: files.length });
        }
        // Verify every file arrived with the same size before switching.
        for (const f of files) if (statSync(join(to, relative(from, f))).size !== statSync(f).size) return { ok: false, error: 'verify' };
      }
      if (to === defaultWorkDir()) await rm(pointerPath(), { force: true });
      else { await mkdir(app.getPath('userData'), { recursive: true }); await writeFile(pointerPath(), JSON.stringify({ folder: to }), 'utf8'); }
      workDirCache = to;
      // The old folder stays until the person removes it.
      return { ok: true, folder: to, old: from };
    } catch (error) {
      return { ok: false, error: 'io', detail: String((error as Error).message).slice(0, 200) };
    }
  });

  ipcMain.handle('open:workdir', () => shell.openPath(workDir()));

  ipcMain.handle('logs:export', async (_event, text: unknown) => {
    const window = getWindow();
    if (!window || typeof text !== 'string') return false;
    const choice = await dialog.showSaveDialog(window, {
      defaultPath: `material-gitlab-host-log-${new Date().toISOString().slice(0, 10)}.txt`,
      filters: [{ name: 'Text', extensions: ['txt'] }],
    });
    if (choice.canceled || !choice.filePath) return false;
    await new Promise<void>((done, fail) => {
      const out = createWriteStream(choice.filePath as string);
      out.on('error', fail);
      out.end(text, () => done());
    });
    return true;
  });

  ipcMain.handle('update:check', () => checkForUpdate(getWindow()));
  ipcMain.handle('update:building', () => checkBuilding());
  ipcMain.handle('update:restart', () => {
    if (updateState.state !== 'ready' || !app.isPackaged) return false;
    const updateExe = resolve(dirname(process.execPath), '..', 'Update.exe');
    spawn(updateExe, ['--processStartAndWait', basename(process.execPath)], { detached: true, stdio: 'ignore' }).unref();
    app.quit();
    return true;
  });

  ipcMain.on('window:control', (_event, what: unknown) => {
    const window = getWindow();
    if (!window) return;
    if (what === 'minimize') window.minimize();
    else if (what === 'maximize') (window.isMaximized() ? window.unmaximize() : window.maximize());
    else if (what === 'close') window.close();
  });
}

function start(): void {
  let mainWindow: BrowserWindow | null = null;
  app.on('second-instance', () => {
    if (!mainWindow) return;
    if (mainWindow.isMinimized()) mainWindow.restore();
    mainWindow.focus();
  });
  app.whenReady().then(async () => {
    registerIpc(() => mainWindow);
    try {
      await syncHostFiles();
    } catch (error) {
      dialog.showErrorBox('Material GitLab Host', `Could not prepare the host files: ${(error as Error).message}`);
    }
    mainWindow = createWindow();
    mainWindow.on('closed', () => {
      mainWindow = null;
    });
    // Background update check after the window is up, then every six hours.
    setTimeout(() => void checkForUpdate(mainWindow), 15000);
    setInterval(() => void checkForUpdate(mainWindow), 6 * 60 * 60 * 1000);
  });
  app.on('window-all-closed', () => app.quit());
}

// ---- Private problem log storage and sending (pure parts live in core/problemLog) -------------
type ProblemFile = { records: ProblemRecord[]; enabled: boolean; repo: null | { login: string; id: number; owner: string; name: string }; lastSentAt: number; failures: number; lastError: string };
const problemsPath = () => join(app.getPath('userData'), 'problem-log.json');
function readProblems(): ProblemFile {
  const base: ProblemFile = { records: [], enabled: false, repo: null, lastSentAt: 0, failures: 0, lastError: '' };
  try { return { ...base, ...JSON.parse(readFileSync(problemsPath(), 'utf8')) }; } catch { return base; }
}
function writeProblems(value: ProblemFile): void {
  try { mkdirSync(app.getPath('userData'), { recursive: true }); writeFileSync(problemsPath(), JSON.stringify(value), 'utf8'); } catch { /* best effort */ }
}
function recordProblem(category: string, code: string): void {
  const log = readProblems();
  log.records = addRecord(log.records, { category, code, at: new Date().toISOString(), version: app.getVersion() });
  writeProblems(log);
}
function problemState() {
  const log = readProblems();
  const preview = makeBatch(log.records, new Date());
  return { enabled: log.enabled, repo: log.repo, count: log.records.length, preview, next: nextAttempt(log.lastSentAt, log.failures), lastSentAt: log.lastSentAt, lastError: log.lastError, ghReady: ghLogin() !== '' };
}
function gh(args: string[], input?: string): { ok: boolean; out: string } {
  const r = spawnSync('gh', args, { encoding: 'utf8', input, windowsHide: true, timeout: 30000 });
  return { ok: r.status === 0, out: (r.stdout || '').trim() };
}
function ghLogin(): string { const r = gh(['api', 'user', '--jq', '.login']); return r.ok ? r.out : ''; }
function repoCheck(owner: string, name: string): RepoCheck | null {
  const login = ghLogin();
  if (!login) return null;
  const r = gh(['api', `repos/${owner}/${name}`, '--jq', '[.id, .owner.login, .name, .private, .permissions.push] | @json']);
  if (!r.ok) return null;
  try { const [id, o, n, priv, push] = JSON.parse(JSON.parse(r.out)); return { login, owner: o, name: n, id, private: priv === true, push: push === true }; } catch { return null; }
}
let sending = false;
async function sendProblems(now: boolean): Promise<{ ok: boolean; error?: string; state: ReturnType<typeof problemState> }> {
  const log = readProblems();
  const done = (ok: boolean, error?: string) => ({ ok, error, state: problemState() });
  if (sending) return done(false, 'busy');
  if (!log.enabled || !log.repo) return done(false, 'off');
  if (!log.records.length) return done(true);
  if (Date.now() < nextAttempt(log.lastSentAt, log.failures)) return done(false, now ? 'hourly-limit' : 'waiting');
  sending = true;
  try {
    const check = repoCheck(log.repo.owner, log.repo.name);
    const blockers = check ? sendBlockers(log.repo, check) : ['gh-unavailable'];
    if (blockers.length) { log.lastError = blockers.join(','); log.enabled = false; writeProblems(log); return done(false, log.lastError); }
    const batch = makeBatch(log.records, new Date())!;
    const path = batchPath(batch);
    const api = `repos/${log.repo.owner}/${log.repo.name}/contents/${path}`;
    // The path comes from the batch's content, so a send that already landed is not written twice.
    const exists = gh(['api', api, '--jq', '.sha']).ok;
    const ok = exists || gh(['api', '-X', 'PUT', api, '-f', `message=Problem batch ${batch.id}`, '-f', `content=${Buffer.from(JSON.stringify(batch, null, 2)).toString('base64')}`]).ok;
    const fresh = readProblems();
    if (ok) { fresh.records = fresh.records.slice(log.records.length); fresh.lastSentAt = Date.now(); fresh.failures = 0; fresh.lastError = ''; }
    else { fresh.failures += 1; fresh.lastError = 'send-failed'; }
    writeProblems(fresh);
    return done(ok, ok ? undefined : 'send-failed');
  } finally { sending = false; }
}

// ---- Codex reset meter reader ---------------------------------------------------------------
type ResetCache = { enabled: boolean; forecast: Forecast | null; events: ResetEvent[]; readAt: number | null; lastTryAt: number; failures: number; retryAfter: number | null; error: string };
const resetPath = () => join(app.getPath('userData'), 'codex-reset.json');
let resetWanted = false;
let resetTimer: NodeJS.Timeout | null = null;
let resetBusy = false;
function readResetCache(): ResetCache {
  const base: ResetCache = { enabled: true, forecast: null, events: [], readAt: null, lastTryAt: 0, failures: 0, retryAfter: null, error: '' };
  try { return { ...base, ...JSON.parse(readFileSync(resetPath(), 'utf8')) }; } catch { return base; }
}
function writeResetCache(c: ResetCache): void { try { mkdirSync(app.getPath('userData'), { recursive: true }); writeFileSync(resetPath(), JSON.stringify(c), 'utf8'); } catch { /* best effort */ } }
function resetState() {
  const c = readResetCache();
  return { ...c, wanted: resetWanted, source: 'https://codex-reset.com/', nextAt: c.lastTryAt ? nextReadAt(c.lastTryAt, c.failures, c.retryAfter) : Date.now() };
}
function scheduleReset(delay: number): void {
  if (resetTimer) clearTimeout(resetTimer);
  resetTimer = setTimeout(() => { void readReset(false); }, Math.max(0, delay));
  resetTimer.unref?.();
}
async function fetchJson(url: string): Promise<{ ok: boolean; json?: unknown; status: number; retryAfter: number | null }> {
  const abort = new AbortController();
  const timer = setTimeout(() => abort.abort(), 15_000);
  try {
    const res = await fetch(url, { headers: { 'User-Agent': `material-gitlab/${app.getVersion()} (+https://github.com/Ding-Ding-Projects/material-gitlab)`, Accept: 'application/json' }, signal: abort.signal });
    const retry = retryAfterMs(res.headers.get('retry-after'));
    if (!res.ok) return { ok: false, status: res.status, retryAfter: retry };
    const text = await res.text();
    if (text.length > 1_000_000) return { ok: false, status: 413, retryAfter: null };
    return { ok: true, json: JSON.parse(text), status: res.status, retryAfter: retry };
  } catch { return { ok: false, status: 0, retryAfter: null }; } finally { clearTimeout(timer); }
}
async function readReset(byHand: boolean): Promise<void> {
  const c = readResetCache();
  if (!c.enabled || resetBusy) return;
  const now = Date.now();
  // Even a press of Try again waits for the source's one-minute limit.
  if (c.lastTryAt && now - c.lastTryAt < MIN_INTERVAL) { if (resetWanted) scheduleReset(c.lastTryAt + MIN_INTERVAL - now); return; }
  if (!byHand && c.lastTryAt && now < nextReadAt(c.lastTryAt, c.failures, c.retryAfter)) { if (resetWanted) scheduleReset(nextReadAt(c.lastTryAt, c.failures, c.retryAfter) - now); return; }
  resetBusy = true;
  try {
    const [f, t] = await Promise.all([fetchJson(FORECAST_URL), fetchJson(TIMELINE_URL)]);
    const fresh = readResetCache();
    fresh.lastTryAt = Date.now();
    if (f.ok && t.ok) {
      fresh.forecast = parseForecast(f.json); fresh.events = parseTimeline(t.json, Date.now(), 30); fresh.readAt = Date.now(); fresh.failures = 0; fresh.retryAfter = null; fresh.error = '';
    } else {
      fresh.failures += 1; fresh.retryAfter = f.retryAfter ?? t.retryAfter; fresh.error = f.status === 429 || t.status === 429 ? 'busy' : 'unreachable';
    }
    writeResetCache(fresh);
    for (const w of BrowserWindow.getAllWindows()) if (!w.isDestroyed()) w.webContents.send('reset:update', resetState());
  } finally { resetBusy = false; }
  const after = readResetCache();
  if (resetWanted && after.enabled) scheduleReset(nextReadAt(after.lastTryAt, after.failures, after.retryAfter) - Date.now());
}
