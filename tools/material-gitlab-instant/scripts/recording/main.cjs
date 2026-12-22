// Records GitLab Instant's own window (not the screen) on an off-screen display while a script
// clicks through a real path in the built renderer. Run through record.sh.
const { app, BrowserWindow } = require('electron');
const { existsSync, readdirSync, writeFileSync } = require('node:fs');
const { join, resolve } = require('node:path');

const frames = resolve(process.argv[process.argv.length - 1] || '');
// Refuse anything but an existing, empty folder, so a wrong argument can never delete files.
if (!existsSync(frames) || readdirSync(frames).length) { console.error(`Frames folder must exist and be empty: ${frames}`); process.exit(2); }
app.disableHardwareAcceleration();

app.whenReady().then(async () => {
  const win = new BrowserWindow({ width: 1280, height: 800, show: true, backgroundColor: '#1a110f',
    webPreferences: { preload: join(__dirname, 'preload.cjs'), contextIsolation: true, sandbox: false } });
  win.webContents.on('console-message', (e) => { if (e.level === 'error') console.log(`[renderer] ${e.message}`); });
  await win.loadFile(join(__dirname, '..', '..', 'app-dist', 'renderer', 'index.html'));
  await win.webContents.executeJavaScript(`localStorage.setItem('material-gitlab-instant.clean-mess.v1', JSON.stringify({ on: false, lastAt: Date.now() })); localStorage.setItem('material-gitlab-instant.sounds.v1', '0');`);
  win.reload();
  await new Promise((r) => win.webContents.once('did-finish-load', r));
  let n = 0; let recording = true; const began = Date.now();
  const grab = async () => { while (recording) { const img = await win.webContents.capturePage(); writeFileSync(join(frames, `f${String(n++).padStart(5, '0')}.png`), img.toPNG()); await new Promise((r) => setTimeout(r, 66)); } };
  const loop = grab();
  const js = (code) => win.webContents.executeJavaScript(code);
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const click = (sel) => js(`document.querySelector(${JSON.stringify(sel)})?.click()`);
  await wait(2000);
  await click('#verify'); await wait(2200);
  await click('#open'); await wait(2000);
  await click('[data-view="plan"]'); await wait(1800);
  await click('[data-view="activity"]'); await wait(1800);
  await click('[data-view="docs"]'); await wait(1500);
  await js(`document.querySelectorAll('.docs__item')[5]?.click()`); await wait(1800);
  await click('[data-view="faq"]'); await wait(1000);
  await js(`document.querySelector('.faq-item summary')?.click()`); await wait(1600);
  await click('#classic-look'); await wait(2000);
  await click('#classic-look'); await wait(1200);
  await click('[data-view="connect"]'); await wait(1500);
  recording = false; await loop;
  const fps = Math.max(1, Math.round((n / ((Date.now() - began) / 1000)) * 10) / 10);
  writeFileSync(join(frames, 'fps.txt'), String(fps));
  console.log(`Captured ${n} frames at ${fps} fps`);
  app.exit(0);
});
