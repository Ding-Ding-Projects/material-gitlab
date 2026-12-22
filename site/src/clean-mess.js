// "Did you clean the mess yet?": a small note at most once every 3 hours, shared across tabs and
// visits through localStorage. It never takes focus and can be put off or turned off.
export const MESS_KEY = 'material-gitlab-site.clean-mess.v1';
export const MESS_EVERY = 3 * 60 * 60 * 1000;
export const MESS_ASK = 'Did you clean the mess yet?';
export const MESS_ATOM = "Your brother's expectations are sky high. Even an atom growing wrong will start a war!";

export function inQuietHours(hour, from, to) {
  return from === to ? false : from < to ? hour >= from && hour < to : hour >= from || hour < to;
}

export function nextMessState(state, now) {
  const m = { on: true, lastAt: 0, quietFrom: 22, quietTo: 8, ...state };
  if (!m.lastAt) return { state: { ...m, lastAt: now }, show: false };
  if (!m.on || now - m.lastAt < MESS_EVERY || inQuietHours(new Date(now).getHours(), m.quietFrom, m.quietTo)) return { state: m, show: false };
  return { state: { ...m, lastAt: now }, show: true };
}

function read(storage) { try { return JSON.parse(storage.getItem(MESS_KEY) ?? '{}'); } catch { return {}; } }
function write(storage, m) { try { storage.setItem(MESS_KEY, JSON.stringify(m)); } catch { /* storage blocked */ } }

export function startCleanMess(doc = document, storage = localStorage) {
  const check = () => {
    const { state, show } = nextMessState(read(storage), Date.now());
    write(storage, state);
    if (!show) return;
    const note = doc.createElement('div');
    note.className = 'mess-note';
    note.setAttribute('role', 'status');
    const text = doc.createElement('span');
    const strong = doc.createElement('strong');
    strong.textContent = MESS_ASK;
    text.append(strong, ` ${MESS_ATOM}`);
    note.append(text);
    for (const [id, label] of [['done', 'Done'], ['later', 'In an hour'], ['off', 'Turn off']]) {
      const b = doc.createElement('button');
      b.type = 'button'; b.textContent = label;
      b.addEventListener('click', () => {
        const m = read(storage);
        if (id === 'later') m.lastAt = Date.now() - MESS_EVERY + 60 * 60 * 1000;
        if (id === 'off') m.on = false;
        write(storage, m); note.remove();
      });
      note.append(b);
    }
    doc.body.append(note);
  };
  setTimeout(check, 5000);
  return setInterval(check, 60 * 1000);
}
