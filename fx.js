'use strict';
// Effects after Aceternity UI, rebuilt without libraries: noise banner drift, background ripple, text hover outline, card spotlight, notch + gooey language search.
(() => {
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const make = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text) e.textContent = text; return e; };
  const pct = (v, a, b) => (v - a) / (b || 1) * 100 + '%';

  // card spotlight: delegated, so cards redrawn by the pages get it too
  document.addEventListener('pointermove', (e) => {
    const c = e.target.closest?.('.card:not(.hero)'); if (!c) return;
    const r = c.getBoundingClientRect(); c.classList.add('spot');
    c.style.setProperty('--mx', pct(e.clientX, r.left, r.width)); c.style.setProperty('--my', pct(e.clientY, r.top, r.height));
  }, { passive: true });

  const hero = document.querySelector('.hero');
  if (hero) {
    // noise background: the three colour clouds of shell.css wander; CSS glides them
    if (!still) {
      const drift = () => { for (const k of ['x1', 'y1', 'x2', 'y2', 'x3', 'y3']) hero.style.setProperty('--' + k, Math.round(Math.random() * 100) + '%'); };
      setTimeout(drift, 300); setInterval(drift, 7000);
    }
    // background ripple: the grid ignores the pointer, so text stays selectable and controls clickable; the hero does the hit test
    const S = 48, grid = make('div', 'ripple'); grid.setAttribute('aria-hidden', 'true'); grid.style.setProperty('--cell', S + 'px'); hero.prepend(grid);
    let cols = 1, lit = null;
    const build = () => {
      cols = Math.ceil(hero.offsetWidth / S); const n = cols * Math.ceil(hero.offsetHeight / S);
      grid.style.gridTemplateColumns = `repeat(${cols}, ${S}px)`;
      if (grid.children.length !== n) grid.replaceChildren(...Array.from({ length: n }, () => make('i')));
    };
    new ResizeObserver(build).observe(hero); build();
    const at = (e) => { const r = hero.getBoundingClientRect(), z = r.width / hero.offsetWidth || 1; return [Math.floor((e.clientX - r.left) / z / S), Math.floor((e.clientY - r.top) / z / S)]; }; // z: CSS zoom on big screens
    const titles = [...hero.querySelectorAll('h2')];
    hero.addEventListener('pointermove', (e) => {
      const [x, y] = at(e), c = grid.children[y * cols + x] || null;
      if (c !== lit) { lit?.classList.remove('lit'); (lit = c)?.classList.add('lit'); }
      for (const t of titles) { const r = t.getBoundingClientRect(); t.style.setProperty('--tx', pct(e.clientX, r.left, r.width)); t.style.setProperty('--ty', pct(e.clientY, r.top, r.height)); }
    });
    hero.addEventListener('pointerleave', () => { lit?.classList.remove('lit'); lit = null; });
    hero.addEventListener('click', (e) => {
      if (still || e.target.closest('a, button, input, select, label, textarea, summary') || String(getSelection())) return;
      const [x, y] = at(e);
      [...grid.children].forEach((c, i) => { c.classList.remove('on'); c.style.setProperty('--d', Math.hypot(i % cols - x, Math.floor(i / cols) - y) * 45 + 'ms'); });
      void grid.offsetWidth;
      for (const c of grid.children) c.classList.add('on');
    });
    // text hover effect: the outline is a copy of the title in ::before, kept in step when a page rewrites the title
    for (const t of titles) {
      const sync = () => { t.dataset.text = t.textContent; };
      t.classList.add('outline'); sync(); new MutationObserver(sync).observe(t, { childList: true, characterData: true, subtree: true });
    }
  }

  // notch: one glass bar, bottom centre, on every page: the language search, then the page's own chart switches
  const LANGS = [['Swift', 'swift', '#F05138', 'swift'], ['Objective-C', 'objc', '#0071E3', 'apple'], ['Zig', 'zig', '#E8920C', 'zig'], ['C', 'c', '#8A9099', 'c'],
    ['Odin', 'odin', '#3882D2', 'odin'], ['Rust', 'rust', '#B7410E', 'rust'], ['Blood', 'blood', '#A3142B'], ['Lisp', 'lisp', '#7B4FA3', 'commonlisp'], ['V', 'v', '#4F7DB8', 'v'],
    ['Nim', 'nim', '#B89500', 'nim'], ['Go', 'go', '#0095BB', 'go'], ['Sweat', 'sweat', '#569A2A'], ['Kujo', 'kujo', '#55606A']];
  const bar = make('nav', 'notch glass'), tray = make('div', 'tray glass'); bar.setAttribute('aria-label', 'Quick controls'); tray.id = 'fx-tray'; tray.hidden = true;
  let open = null;
  const close = () => {
    tray.hidden = true; open = null; goo.classList.toggle('open', q.value !== '' || document.activeElement === q);
    q.setAttribute('aria-expanded', 'false'); q.removeAttribute('aria-activedescendant');
    for (const b of bar.querySelectorAll('.grp')) b.setAttribute('aria-expanded', 'false');
  };

  // gooey input: the filter lives in an inline SVG; no request
  document.body.insertAdjacentHTML('beforeend', '<svg width="0" height="0" style="position:absolute" aria-hidden="true" focusable="false"><filter id="fx-goo"><feGaussianBlur in="SourceGraphic" stdDeviation="5" result="b"/><feColorMatrix in="b" values="1 0 0 0 0 0 1 0 0 0 0 0 1 0 0 0 0 0 20 -9" result="g"/><feComposite in="SourceGraphic" in2="g" operator="atop"/></filter></svg>');
  const goo = make('div', 'goo'), q = make('input');
  goo.innerHTML = '<div class="goo-bg" aria-hidden="true"><i></i><i></i></div><label for="fx-q"><span class="sr">Find a language</span><svg width="15" height="15" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" aria-hidden="true"><circle cx="7" cy="7" r="5"/><path d="m11 11 3.5 3.5"/></svg></label>';
  Object.assign(q, { id: 'fx-q', type: 'search', placeholder: 'Find a language', autocomplete: 'off', spellcheck: false });
  for (const [k, v] of [['role', 'combobox'], ['aria-expanded', 'false'], ['aria-controls', 'fx-tray'], ['aria-autocomplete', 'list']]) q.setAttribute(k, v);
  goo.append(q); bar.append(goo);
  let active = 0;
  const options = () => [...tray.querySelectorAll('[role=option]')];
  const mark = () => options().forEach((o, i) => { o.classList.toggle('act', i === active); o.setAttribute('aria-selected', String(i === active)); if (i === active) q.setAttribute('aria-activedescendant', o.id); });
  const list = () => {
    const s = q.value.trim().toLowerCase(), hits = LANGS.filter(([n, slug]) => !s || n.toLowerCase().includes(s) || slug.startsWith(s));
    open = 'lang'; active = 0; goo.after(tray); tray.hidden = false; tray.setAttribute('role', 'listbox'); tray.setAttribute('aria-label', 'Languages'); q.setAttribute('aria-expanded', 'true');
    for (const b of bar.querySelectorAll('.grp')) b.setAttribute('aria-expanded', 'false');
    tray.replaceChildren(...(hits.length ? hits.map(([n, slug, c, icon]) => {
      const a = make('a'), tile = make('span', 'ico', icon ? null : n[0]);
      a.href = 'language.html?l=' + slug; a.id = 'fx-o-' + slug; a.tabIndex = -1; a.setAttribute('role', 'option'); tile.style.setProperty('--c', c);
      if (icon) { const img = make('img'); img.src = 'icons/' + icon + '.svg'; img.alt = ''; tile.append(img); }
      a.append(tile, n); return a;
    }) : [make('span', 'none', 'No language by that name')]));
    q.removeAttribute('aria-activedescendant'); if (hits.length) mark();
  };
  q.addEventListener('focus', () => { goo.classList.add('open'); list(); });
  q.addEventListener('input', list);
  q.addEventListener('keydown', (e) => {
    const o = options();
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); if (open !== 'lang') list(); else if (o.length) { active = (active + (e.key === 'ArrowDown' ? 1 : o.length - 1)) % o.length; mark(); } }
    else if (e.key === 'Enter' && open === 'lang' && o[active]) { e.preventDefault(); location.href = o[active].href; }
  });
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
