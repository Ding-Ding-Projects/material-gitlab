// Board runtime for the design gallery. It renders the saved design boards on this site with
// no outside service: a board is an <x-dc> element holding a <helmet> (head content), a
// template, and a <script type="text/x-dc"> that defines `class Component extends DCLogic`.
// Templates use {{expressions}} in text and attributes, <sc-for list as> to repeat and
// <sc-if value> to show conditionally, and on* attributes that name a handler function.
// Every interaction re-renders from the component's renderVals(), exactly like the editor.
(function () {
  'use strict';
  class DCLogic {
    constructor(props) { this.props = props || {}; this.state = this.state || {}; }
    setState(patch) { this.state = Object.assign({}, this.state, typeof patch === 'function' ? patch(this.state) : patch); schedule(); }
    renderVals() { return {}; }
  }
  window.DCLogic = DCLogic;

  let component = null; let template = null; let mount = null; let queued = false;
  function schedule() { if (queued) return; queued = true; requestAnimationFrame(() => { queued = false; render(); }); }

  const EXPR = /\{\{([\s\S]+?)\}\}/g;
  const cache = new Map();
  function evaluate(expr, scope) {
    let fn = cache.get(expr);
    if (!fn) {
      try { fn = new Function('scope', `with (scope) { return (${expr}); }`); } catch { fn = () => undefined; }
      cache.set(expr, fn);
    }
    try { return fn(scope); } catch { return undefined; }
  }
  function only(text) { const m = /^\s*\{\{([\s\S]+?)\}\}\s*$/.exec(text); return m ? m[1] : null; }
  function interpolate(text, scope) { return text.replace(EXPR, (_, e) => { const v = evaluate(e, scope); return v == null ? '' : String(v); }); }

  function renderNode(node, scope, out) {
    if (node.nodeType === Node.TEXT_NODE) { out.appendChild(document.createTextNode(node.nodeValue.includes('{{') ? interpolate(node.nodeValue, scope) : node.nodeValue)); return; }
    if (node.nodeType !== Node.ELEMENT_NODE) return;
    const tag = node.tagName.toLowerCase();
    if (tag === 'sc-for') {
      const listExpr = only(node.getAttribute('list') || '');
      const list = listExpr ? evaluate(listExpr, scope) : [];
      const as = node.getAttribute('as') || 'item';
      (Array.isArray(list) ? list : []).forEach((item, index) => {
        const inner = Object.create(scope); inner[as] = item; inner.index = index;
        for (const child of node.childNodes) renderNode(child, inner, out);
      });
      return;
    }
    if (tag === 'sc-if') {
      const e = only(node.getAttribute('value') || '');
      if (e && evaluate(e, scope)) for (const child of node.childNodes) renderNode(child, scope, out);
      return;
    }
    const ns = node.namespaceURI;
    const el = ns && ns !== 'http://www.w3.org/1999/xhtml' ? document.createElementNS(ns, node.tagName) : document.createElement(tag);
    for (const attr of node.attributes) {
      const name = attr.name; const value = attr.value;
      if (/^hint-/.test(name)) continue;
      if (/^on[a-z]+$/i.test(name)) {
        const e = only(value);
        const handler = e ? evaluate(e, scope) : null;
        if (typeof handler === 'function') el.addEventListener(name.slice(2).toLowerCase(), (ev) => handler(ev));
        continue;
      }
      if (!value.includes('{{')) { el.setAttribute(name, value); continue; }
      const e = only(value);
      const v = e ? evaluate(e, scope) : interpolate(value, scope);
      if (v === false || v == null) continue;
      if (name === 'value' && 'value' in el) el.value = String(v);
      el.setAttribute(name, v === true ? '' : String(v));
    }
    const target = tag === 'template' ? el.content : el;
    for (const child of (node.content || node).childNodes) renderNode(child, scope, target);
    out.appendChild(el);
  }

  function render() {
    const vals = component ? component.renderVals() || {} : {};
    const scope = Object.assign(Object.create(null), vals);
    const frag = document.createDocumentFragment();
    for (const child of template.childNodes) renderNode(child, scope, frag);
    mount.replaceChildren(frag);
  }

  function start() {
    const host = document.querySelector('x-dc');
    if (!host) return;
    const helmet = host.querySelector('helmet');
    if (helmet) { for (const child of [...helmet.childNodes]) document.head.appendChild(child); helmet.remove(); }
    const code = document.querySelector('script[type="text/x-dc"]');
    let Component = null;
    if (code) {
      try { Component = new Function('DCLogic', `${code.textContent}\n;return typeof Component !== 'undefined' ? Component : null;`)(DCLogic); } catch (e) { console.error('Board script failed', e); }
    }
    let props = {};
    try { props = JSON.parse(code?.getAttribute('data-props') || '{}'); } catch { /* none */ }
    component = Component ? new Component(props) : null;
    template = document.createElement('div');
    template.append(...host.childNodes);
    mount = document.createElement('div');
    mount.className = 'board-root';
    host.replaceWith(mount);
    render();
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start); else start();
})();
