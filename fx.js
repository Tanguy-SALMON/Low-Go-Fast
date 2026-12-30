'use strict';
// Effects after Aceternity UI, rebuilt without libraries: noise banner drift, notch + gooey language search.
(() => {
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const make = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text) e.textContent = text; return e; };

  addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && (open || document.activeElement === q)) { q.value = ''; close(); q.blur(); }
    else if (e.key === '/' && !e.target.closest?.('input, textarea, select, [contenteditable]')) { e.preventDefault(); q.focus(); }
  });
  bar.addEventListener('focusout', (e) => { if (!bar.contains(e.relatedTarget)) close(); });
  addEventListener('pointerdown', (e) => { if (!bar.contains(e.target)) close(); });
  tray.addEventListener('mousedown', (e) => e.preventDefault()); // keep focus in the field, or Safari closes the tray before the click lands

  // chart switches: each button group of the page becomes a notch group showing its current value
  const groups = [...document.querySelectorAll('main .seg[role=group][aria-label]')].filter((g) => g.querySelector('button'));
  for (const g of groups) {
    const b = make('button', 'grp'), k = make('span', 'k', g.getAttribute('aria-label')), v = make('b');
    b.type = 'button'; b.setAttribute('aria-expanded', 'false'); b.setAttribute('aria-controls', 'fx-tray'); b.append(k, v);
    const show = () => { v.textContent = g.querySelector('[aria-pressed=true]')?.firstChild?.textContent.trim() || ''; };
    show(); new MutationObserver(show).observe(g, { subtree: true, childList: true, attributes: true, attributeFilter: ['aria-pressed'] });
    b.addEventListener('click', () => {
      if (open === g) return close();
      close(); open = g; b.setAttribute('aria-expanded', 'true'); b.after(tray); tray.hidden = false; tray.removeAttribute('role'); tray.setAttribute('aria-label', g.getAttribute('aria-label'));
      tray.replaceChildren(...[...g.querySelectorAll('button')].map((real) => {
        const o = make('button', '', real.firstChild?.textContent.trim()); o.type = 'button'; o.setAttribute('aria-pressed', real.getAttribute('aria-pressed') || 'false');
        o.addEventListener('click', () => { real.click(); (real.closest('section') || g).scrollIntoView({ behavior: still ? 'auto' : 'smooth', block: 'nearest' }); close(); b.focus(); });
        return o;
      }));
    });
    bar.append(make('span', 'sep'), b);
  }
  bar.append(tray); document.body.append(bar);
})();
