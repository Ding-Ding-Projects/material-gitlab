// Local Base64 toolkit for Material GitLab Host. Plain script: sets window.MaterialBase64.
// Standard, URL-safe and MIME variants, padding and line length, strict or lenient decoding
// with the exact offset of the first bad character, text encodings, and data: URLs.
(function (root) {
  'use strict';
  const STD = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  const URL = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';

  /** bytes (Uint8Array) -> Base64 text. variant: 'standard' | 'url' | 'mime'. */
  function encode(bytes, opts) {
    const o = Object.assign({ variant: 'standard', pad: true, lineLength: 0 }, opts || {});
    const alpha = o.variant === 'url' ? URL : STD;
    let out = '';
    let i = 0;
    for (; i + 2 < bytes.length; i += 3) {
      const n = (bytes[i] << 16) | (bytes[i + 1] << 8) | bytes[i + 2];
      out += alpha[n >> 18] + alpha[(n >> 12) & 63] + alpha[(n >> 6) & 63] + alpha[n & 63];
    }
    const rest = bytes.length - i;
    if (rest === 1) { const n = bytes[i] << 16; out += alpha[n >> 18] + alpha[(n >> 12) & 63] + (o.pad ? '==' : ''); }
    else if (rest === 2) { const n = (bytes[i] << 16) | (bytes[i + 1] << 8); out += alpha[n >> 18] + alpha[(n >> 12) & 63] + alpha[(n >> 6) & 63] + (o.pad ? '=' : ''); }
    const line = o.variant === 'mime' ? (o.lineLength || 76) : o.lineLength;
    if (line > 0) out = out.replace(new RegExp(`(.{${line}})(?=.)`, 'g'), o.variant === 'mime' ? '$1\r\n' : '$1\n');
    return out;
  }

  /**
   * Base64 text -> { ok, bytes } or { ok: false, offset, error }. Strict mode rejects any
   * character outside the variant's alphabet, wrong padding and whitespace (MIME allows line
   * breaks). Lenient mode skips whitespace and accepts both alphabets and missing padding.
   */
  function decode(text, opts) {
    const o = Object.assign({ variant: 'standard', strict: true }, opts || {});
    const vals = [];
    let padAt = -1;
    for (let i = 0; i < text.length; i++) {
      const c = text[i];
      if (c === '\r' || c === '\n' || c === ' ' || c === '\t') {
        if (o.strict && o.variant !== 'mime') return { ok: false, offset: i, error: 'whitespace is not allowed in strict mode' };
        continue;
      }
      if (c === '=') { if (padAt < 0) padAt = vals.length; continue; }
      if (padAt >= 0) return { ok: false, offset: i, error: 'data after padding' };
      let v = (o.variant === 'url' ? URL : STD).indexOf(c);
      if (v < 0 && !o.strict) v = (o.variant === 'url' ? STD : URL).indexOf(c);
      if (v < 0) return { ok: false, offset: i, error: `"${c}" is not a Base64 character` };
      vals.push(v);
    }
    const rem = vals.length % 4;
    if (rem === 1) return { ok: false, offset: text.length, error: 'the text ends in the middle of a group' };
    if (o.strict && o.variant !== 'url' && rem !== 0 && padAt < 0) return { ok: false, offset: text.length, error: 'missing padding' };
    const bytes = new Uint8Array(Math.floor((vals.length * 3) / 4));
    let b = 0;
    for (let i = 0; i < vals.length; i += 4) {
      const n = (vals[i] << 18) | (vals[i + 1] << 12) | ((vals[i + 2] ?? 0) << 6) | (vals[i + 3] ?? 0);
      bytes[b++] = n >> 16;
      if (i + 2 < vals.length) bytes[b++] = (n >> 8) & 255;
      if (i + 3 < vals.length) bytes[b++] = n & 255;
    }
    return { ok: true, bytes };
  }

  function textToBytes(text, encoding) {
    if (encoding === 'utf-16le') { const out = new Uint8Array(text.length * 2); for (let i = 0; i < text.length; i++) { const c = text.charCodeAt(i); out[i * 2] = c & 255; out[i * 2 + 1] = c >> 8; } return out; }
    if (encoding === 'latin1') { const out = new Uint8Array(text.length); for (let i = 0; i < text.length; i++) { const c = text.charCodeAt(i); if (c > 255) throw new Error(`Character at ${i} is not in Latin-1.`); out[i] = c; } return out; }
    return new TextEncoder().encode(text);
  }
  function bytesToText(bytes, encoding) {
    return new TextDecoder(encoding === 'latin1' ? 'iso-8859-1' : encoding || 'utf-8', { fatal: false }).decode(bytes);
  }

  function buildDataUrl(mime, bytes) { return `data:${mime || 'application/octet-stream'};base64,${encode(bytes)}`; }
  function parseDataUrl(url) {
    const m = /^data:([^;,]*)((?:;[^;,]*)*?)(;base64)?,(.*)$/s.exec(url.trim());
    if (!m) return { ok: false, error: 'not a data: URL' };
    if (!m[3]) return { ok: true, mime: m[1] || 'text/plain', bytes: new TextEncoder().encode(decodeURIComponent(m[4])) };
    const d = decode(m[4], { strict: false });
    return d.ok ? { ok: true, mime: m[1] || 'text/plain', bytes: d.bytes } : Object.assign({ ok: false }, d);
  }

  /** Guesses a type from the first bytes, for the safe preview. */
  function sniff(bytes) {
    const h = (n) => Array.from(bytes.slice(0, n), (x) => x.toString(16).padStart(2, '0')).join('');
    if (h(8) === '89504e470d0a1a0a') return 'image/png';
    if (h(3) === 'ffd8ff') return 'image/jpeg';
    if (h(4) === '47494638') return 'image/gif';
    if (h(4) === '25504446') return 'application/pdf';
    if (h(4) === '504b0304') return 'application/zip';
    if (h(4) === '52494646' && bytesToText(bytes.slice(8, 12)) === 'WEBP') return 'image/webp';
    const sample = bytes.slice(0, 512);
    return sample.every((x) => x === 9 || x === 10 || x === 13 || (x >= 32 && x !== 127)) ? 'text/plain' : 'application/octet-stream';
  }

  async function sha256(bytes) {
    const d = await crypto.subtle.digest('SHA-256', bytes);
    return Array.from(new Uint8Array(d), (x) => x.toString(16).padStart(2, '0')).join('');
  }

  root.MaterialBase64 = { encode, decode, textToBytes, bytesToText, buildDataUrl, parseDataUrl, sniff, sha256 };
})(typeof window !== 'undefined' ? window : globalThis);
