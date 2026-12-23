// Classic look: one switch that turns off every Material style and animation on the site and
// shows plain browser controls instead, so the page is lighter on memory. Nothing is removed:
// every section, link and tool stays where it was. The choice is kept in localStorage.
export const CLASSIC_KEY = 'material-gitlab-site.classic-look.v1';
export const CLASSIC_CSS = [
  '*{animation:none!important;transition:none!important;scroll-behavior:auto!important}',
  'html{color-scheme:light dark}',
  'body{margin:0 auto;max-width:980px;padding:8px 16px 40px;font:16px/1.5 system-ui,sans-serif;background:Canvas;color:CanvasText}',
  'img,video,canvas{max-width:100%;height:auto}svg{max-width:100%;max-height:4em}',
  'button,input,select,textarea{font:inherit}a{color:LinkText}[hidden]{display:none!important}',
  'header,nav,section,article,footer,aside{display:block;margin:12px 0}',
  'table{border-collapse:collapse}td,th{border:1px solid GrayText;padding:4px 6px}',
  '.classic-look-toggle{margin:4px 0}',
].join('\n');

export function readClassic(storage) {
  try { return storage.getItem(CLASSIC_KEY) === '1'; } catch { return false; }
}

export function writeClassic(storage, on) {
  try { storage.setItem(CLASSIC_KEY, on ? '1' : '0'); } catch { /* storage blocked */ }
}

// Turns every stylesheet on the page off (or back on) and adds the one plain stylesheet.
export function applyClassicLook(doc, on) {
  for (const el of doc.querySelectorAll('link[rel="stylesheet"], style')) {
    if (el.hasAttribute('data-classic-look')) continue;
    el.disabled = on;
  }
  let plain = doc.querySelector('style[data-classic-look]');
  if (on && !plain) {
    plain = doc.createElement('style');
    plain.setAttribute('data-classic-look', '');
    plain.textContent = CLASSIC_CSS;
    doc.head.append(plain);
  }
  if (!on && plain) plain.remove();
  doc.documentElement.dataset.look = on ? 'classic' : 'material';
  for (const b of doc.querySelectorAll('[data-classic-toggle]')) {
    b.setAttribute('aria-pressed', String(on));
    b.textContent = on ? 'Back to the Material look' : 'Classic look';
  }
}

export function startClassicLook(doc = document, storage = localStorage) {
  const header = doc.querySelector('.site-header');
  if (header && !doc.querySelector('[data-classic-toggle]')) {
    const b = doc.createElement('button');
    b.type = 'button';
    b.className = 'classic-look-toggle';
    b.setAttribute('data-classic-toggle', '');
    b.title = 'Plain browser controls with no animation, so the page uses less memory. Every feature stays.';
    b.addEventListener('click', () => {
      const on = !readClassic(storage);
      writeClassic(storage, on);
      applyClassicLook(doc, on);
    });
    header.append(b);
  }
  applyClassicLook(doc, readClassic(storage));
}
