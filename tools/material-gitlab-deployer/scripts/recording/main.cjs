// Records Material GitLab Host's own window (not the screen) on an off-screen display while a
// script clicks through a real path in the built renderer. Frames are captured from the window.
// Run through record.sh, which passes an empty frames folder and encodes the frames afterwards.
const { app, BrowserWindow } = require('electron');
const { existsSync, readdirSync, writeFileSync } = require('node:fs');
const { join, resolve } = require('node:path');

const frames = resolve(process.argv[process.argv.length - 1] || '');
// Refuse anything but an existing, empty folder, so a wrong argument can never delete files.
if (!existsSync(frames) || readdirSync(frames).length) { console.error(`Frames folder must exist and be empty: ${frames}`); process.exit(2); }
app.disableHardwareAcceleration();

app.whenReady().then(async () => {
  const win = new BrowserWindow({ width: 1280, height: 800, show: true, frame: false, backgroundColor: '#1a110f',
    webPreferences: { preload: join(__dirname, 'preload.cjs'), contextIsolation: true, sandbox: false } });
  win.webContents.on('console-message', (e) => { if (e.level === 'error') console.log(`[renderer] ${e.message}`); });
  await win.loadFile(join(__dirname, '..', '..', 'dist', 'renderer', 'index.html'));
  // Dark theme, setup done, every tab open, no reminder or sounds during the take.
  await win.webContents.executeJavaScript(`(() => { const k='material-gitlab-host.v1'; const p=JSON.parse(localStorage.getItem(k)||'{}'); p.theme='dark'; p.setup={done:true,step:4,installDocker:true,firewall:true,target:'docker'}; p.mess={on:false,lastAt:Date.now(),quietFrom:22,quietTo:8}; p.sound={on:false,volume:0}; p.tabs={order:[],closed:[],seen:[],pinned:[],active:'overview'}; localStorage.setItem(k, JSON.stringify(p)); })()`);
  win.reload();
  await new Promise((r) => win.webContents.once('did-finish-load', r));
  let n = 0; let recording = true; const began = Date.now();
  const grab = async () => { while (recording) { const img = await win.webContents.capturePage(); writeFileSync(join(frames, `f${String(n++).padStart(5, '0')}.png`), img.toPNG()); await new Promise((r) => setTimeout(r, 66)); } };
  const loop = grab();
  const js = (code) => win.webContents.executeJavaScript(code);
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const click = (sel) => js(`document.querySelector(${JSON.stringify(sel)})?.click()`);
  const tab = (id) => click(`[data-tab="${id}"]`);
  await wait(4500);                                  // Overview, then Update coming soon slides in
  await click('#start-btn'); await wait(2800);       // start, then health fills the stats
  await tab('setup'); await wait(1800);
  await tab('settings'); await wait(2200);
  await tab('tools'); await wait(1200);
  await js(`(() => { const el = document.querySelector('#b64-in'); el.value = 'Material GitLab'; el.dispatchEvent(new Event('input', { bubbles: true })); })()`); await wait(1800);
  await tab('docs'); await wait(1500);
  await js(`document.querySelectorAll('.docs__item')[3]?.click()`); await wait(1800);
  await tab('faq'); await wait(1000);
  await js(`document.querySelector('.faq-item summary')?.click()`); await wait(1800);
  await tab('confusion'); await wait(1500);
  await js(`(() => { const t = document.querySelector('[data-tab="overview"]'); t.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, clientX: 120, clientY: 170 })); })()`); await wait(2000);
  await js(`document.getElementById('tab-menu')?.remove()`);
  await tab('overview'); await wait(1500);
  recording = false; await loop;
  const fps = Math.max(1, Math.round((n / ((Date.now() - began) / 1000)) * 10) / 10);
  writeFileSync(join(frames, 'fps.txt'), String(fps));
  console.log(`Captured ${n} frames at ${fps} fps`);
  app.exit(0);
});
