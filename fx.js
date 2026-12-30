'use strict';
// Effects after Aceternity UI, rebuilt without libraries: noise banner drift, card spotlight, notch + gooey language search.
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
    // noise background: a new random composition on every visit and every language. The three lights take one third of the
    // width each (in random order), so they never pile up; height and size are free. Then they wander slowly
    const rnd = (a, b) => Math.round(a + Math.random() * (b - a));
    const compose = () => {
      const thirds = [[2, 30], [36, 66], [70, 98]].sort(() => Math.random() - .5);
      thirds.forEach(([a, b], i) => {
        hero.style.setProperty('--x' + (i + 1), rnd(a, b) + '%');
        hero.style.setProperty('--y' + (i + 1), (Math.random() < .5 ? rnd(-5, 30) : rnd(70, 110)) + '%');
        hero.style.setProperty('--r' + (i + 1), rnd(40, 70) + '%');
      });
    };
    const place = () => { hero.style.transition = 'none'; compose(); void hero.offsetWidth; hero.style.transition = ''; }; // jump, no glide
    place();
    new MutationObserver(place).observe(hero, { attributes: true, attributeFilter: ['data-lang', 'data-vs'] });
    if (!still) { setTimeout(compose, 300); setInterval(compose, 40000); }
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
