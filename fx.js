'use strict';
// Effects after Aceternity UI, rebuilt without libraries: noise banner drift, sparkles, navbar menu, notch + gooey language search.
(() => {
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const make = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text) e.textContent = text; return e; };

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
    ['Nim', 'nim', '#B89500', 'nim'], ['Go', 'go', '#0095BB', 'go'], ['Sweat', 'sweat', '#569A2A'], ['Kujo', 'kujo', '#55606A'],
    ['Gleam', 'gleam', '#E0479E', 'gleam'], ['Elixir', 'elixir', '#9B51E0', 'elixir'], ['OCaml', 'ocaml', '#A0621C', 'ocaml'], ['MoonBit', 'moonbit', '#5B4BDB'], ['TypeScript', 'typescript', '#234A85', 'typescript'], ['Python', 'python', '#12A57F', 'python'], ['Grace', 'grace', '#00796B']];
  const bar = make('nav', 'notch glass'), tray = make('div', 'tray glass'); bar.setAttribute('aria-label', 'Quick controls'); tray.id = 'fx-tray'; tray.hidden = true;
  let open = null;
  const close = () => {
    tray.hidden = true; open = null; goo.classList.toggle('open', q.value !== '' || document.activeElement === q);
    q.setAttribute('aria-expanded', 'false'); q.removeAttribute('aria-activedescendant');
    for (const b of bar.querySelectorAll('.grp')) b.setAttribute('aria-expanded', 'false');
  };

  // the language search; its liquid (blur) filter was removed, it rounded every corner
  const goo = make('div', 'goo'), q = make('input');
  goo.innerHTML = '<div class="goo-bg" aria-hidden="true"><i></i><i></i></div><label for="fx-q"><span class="sr">Find a language</span><svg width="14" height="14" viewBox="0 0 12 12" fill="currentColor" shape-rendering="crispEdges" aria-hidden="true"><rect x="2" y="0" width="1" height="1"/><rect x="3" y="0" width="1" height="1"/><rect x="4" y="0" width="1" height="1"/><rect x="5" y="0" width="1" height="1"/><rect x="1" y="1" width="1" height="1"/><rect x="6" y="1" width="1" height="1"/><rect x="0" y="2" width="1" height="1"/><rect x="7" y="2" width="1" height="1"/><rect x="0" y="3" width="1" height="1"/><rect x="7" y="3" width="1" height="1"/><rect x="0" y="4" width="1" height="1"/><rect x="7" y="4" width="1" height="1"/><rect x="0" y="5" width="1" height="1"/><rect x="7" y="5" width="1" height="1"/><rect x="1" y="6" width="1" height="1"/><rect x="6" y="6" width="1" height="1"/><rect x="2" y="7" width="1" height="1"/><rect x="3" y="7" width="1" height="1"/><rect x="4" y="7" width="1" height="1"/><rect x="5" y="7" width="1" height="1"/><rect x="6" y="7" width="1" height="1"/><rect x="7" y="8" width="1" height="1"/><rect x="8" y="8" width="1" height="1"/><rect x="8" y="9" width="1" height="1"/><rect x="9" y="9" width="1" height="1"/><rect x="9" y="10" width="1" height="1"/><rect x="10" y="10" width="1" height="1"/><rect x="10" y="11" width="1" height="1"/><rect x="11" y="11" width="1" height="1"/></svg></label>';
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

  // sparkles (home banner): small twinkling dots drifting up
  const home = document.querySelector('#answer.hero');
  if (home) {
    const cv = make('canvas', 'sparkles'), g = cv.getContext('2d'); cv.setAttribute('aria-hidden', 'true'); home.append(cv);
    let w = 0, h = 0, dots = [];
    const draw = (t) => {
      g.clearRect(0, 0, w, h); g.fillStyle = '#fff';
      for (const d of dots) { g.globalAlpha = .15 + .75 * Math.abs(Math.sin(t / d.p + d.o)); g.beginPath(); g.arc(d.x, (d.y - t * d.v % h + h) % h, d.r, 0, 7); g.fill(); }
    };
    new ResizeObserver(() => {
      w = home.clientWidth; h = home.clientHeight; const k = devicePixelRatio || 1; cv.width = w * k; cv.height = h * k; g.setTransform(k, 0, 0, k, 0, 0);
      dots = Array.from({ length: Math.round(w * h / 2600) }, () => ({ x: Math.random() * w, y: Math.random() * h, r: .4 + Math.random() * .9, p: 500 + Math.random() * 1400, o: Math.random() * 7, v: .002 + Math.random() * .008 }));
      draw(0);
    }).observe(home);
    if (!still) requestAnimationFrame(function tick(t) { draw(t); requestAnimationFrame(tick); });
  }

  // navbar menu: one card that glides under the hovered (or focused) header link
  const panel = make('div', 'navmenu glass'); panel.hidden = true; document.body.append(panel);
  const link = (href, title, sub) => { const a = make('a', 'row'); a.href = href; a.append(make('b', '', title), make('span', '', sub)); return a; };
  const MENUS = {
    lang: () => [make('div', 'langs')].map((box) => { box.append(...LANGS.slice().sort((a, b) => a[0].localeCompare(b[0])).map(([n, slug, c, icon]) => {
      const a = make('a'), tile = make('span', 'ico', icon ? null : n[0]); a.href = 'language.html?l=' + slug; tile.style.setProperty('--c', c);
      if (icon) { const img = make('img'); img.src = 'icons/' + icon + '.svg'; img.alt = ''; tile.append(img); }
      a.append(tile, n); return a; })); return box; }),
    rank: () => [link('index.html#ranking', 'Speed chart', 'Compute seconds, C as the reference'), link('ranking.html', 'Full ranking', 'Every metric, every language')],
    test: () => [link('test.html', 'How the test works', 'One backtest, same output everywhere'), link('reproduce.html', 'Run it yourself', 'Sources and exact commands')],
  };
  const kind = (href) => /^language\.html/.test(href) ? 'lang' : /(^|#)rank/.test(href) ? 'rank' : /^(test|reproduce)\.html/.test(href) ? 'test' : null;
  let shut;
  const hide = () => { shut = setTimeout(() => { panel.hidden = true; }, 180); };
  const show = (a) => {
    const id = kind(a.getAttribute('href') || ''); clearTimeout(shut); if (!id) { panel.hidden = true; return; }
    panel.replaceChildren(...MENUS[id]()); panel.hidden = false;
    const r = a.getBoundingClientRect(), W = panel.offsetWidth;
    panel.style.left = Math.max(8, Math.min(innerWidth - W - 8, r.left + r.width / 2 - W / 2)) + 'px'; panel.style.top = r.bottom + 10 + 'px';
  };
  for (const a of document.querySelectorAll('.top .nav a')) {
    a.addEventListener('pointerenter', (e) => { if (e.pointerType === 'mouse') show(a); });
    a.addEventListener('focus', () => show(a));
    a.addEventListener('pointerleave', hide); a.addEventListener('blur', hide);
  }
  panel.addEventListener('pointerenter', () => clearTimeout(shut)); panel.addEventListener('pointerleave', hide);
  panel.addEventListener('focusin', () => clearTimeout(shut)); panel.addEventListener('focusout', hide);
  addEventListener('keydown', (e) => { if (e.key === 'Escape') panel.hidden = true; });
  addEventListener('scroll', () => { panel.hidden = true; }, { passive: true });
})();

// dither style (square corners, animated ordered-dither background), day or night as the system is set
(() => {
  const root = document.documentElement, top = document.querySelector('.top'); if (!top) return;
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  // one style, dither; day or night follows the system, there is no switch
  const dark = matchMedia('(prefers-color-scheme: dark)');
  const state = { style: 'dither', theme: dark.matches ? 'dark' : 'light' };
  root.dataset.style = state.style; root.dataset.theme = state.theme;
  const BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5], CELL = 3, layers = [];
  const layer = (parent, rgb, cls) => {
    const cv = document.createElement('canvas'); cv.className = 'dither ' + cls; cv.setAttribute('aria-hidden', 'true'); parent.prepend(cv);
    layers.push({ cv, g: cv.getContext('2d'), rgb });
  };
  // one field for the whole page, in viewport cells: the banner colours the very same pattern, so there is only one dither
  const field = (x, y, s) => (Math.sin(x / 47 + s) + Math.sin(y / 31 - s * 1.3) + Math.sin((x + y) / 71 + s * .7)) / 6 + .5;
  const bayer = (x, y) => BAYER[(y & 3) * 4 + (x & 3)];
  const size = (cv, w, h, cell) => { if (cv.width !== w || cv.height !== h) { cv.width = w; cv.height = h; } cv.style.width = w * cell + 'px'; cv.style.height = h * cell + 'px'; };
  const draw = (t) => {
    const s = t / 9000;
    for (const { cv, g, rgb } of layers) {
      if (rgb === null) { banner(cv, g, s); continue; }
      const w = Math.ceil(innerWidth / CELL), h = Math.ceil(innerHeight / CELL); size(cv, w, h, CELL);
      const img = g.createImageData(w, h), [r, gg, b, a] = rgb();
      for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const v = field(x, y, s); if (v * v * 16 > bayer(x, y) + 2) img.data.set([r, gg, b, a], (y * w + x) * 4); }
      g.putImageData(img, 0, 0);
    }
  };
  // banner: the page's dots in the language's colour, with more contrast, plus a half tone around them; calmer on the left, under the text
  const banner = (cv, g, s) => {
    const box = hero.getBoundingClientRect(); if (!box.width) return;
    const zoom = box.width / hero.offsetWidth || 1, cell = CELL / zoom; // wide screens zoom the page: a cell stays 3 screen pixels
    const ox = Math.floor(box.left / CELL), oy = Math.floor(box.top / CELL), w = Math.ceil(box.width / CELL) + 1, h = Math.ceil(box.height / CELL) + 1;
    size(cv, w, h, cell); cv.style.left = (ox * CELL - box.left) / zoom + 'px'; cv.style.top = (oy * CELL - box.top) / zoom + 'px';
    const css = getComputedStyle(hero), hex = (v) => { const c = css.getPropertyValue(v).trim(); return /^#[0-9a-f]{6}$/i.test(c) ? [1, 3, 5].map((i) => parseInt(c.slice(i, i + 2), 16)) : null; };
    const home = !hero.dataset.lang, one = home ? [150, 22, 38] : hex('--c1') || [255, 103, 0], two = home ? one : hex('--c2') || one; // home: grey to dark red
    const mix = (c, k) => c.map((v) => v * k), grey = [44, 43, 48];
    const img = g.createImageData(w, h);
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      const X = x + ox, Y = y + oy, v = field(X, Y, s), t = x / w, th = bayer(X, Y), lit = v * v * 16 > th + 2, half = v * 16 > th + 3;
      let c = t > (th + .5) / 16 ? two : one;
      if (home) c = grey.map((k, i) => k + (c[i] - k) * t);
      const out = mix(c, lit ? .55 + .45 * t : half ? .36 + .26 * t : .16 + .16 * t), o = (y * w + x) * 4;
      img.data[o] = out[0]; img.data[o + 1] = out[1]; img.data[o + 2] = out[2]; img.data[o + 3] = 255;
    }
    g.putImageData(img, 0, 0);
  };
  layer(document.body, () => state.theme === 'dark' ? [255, 255, 255, 22] : [29, 29, 31, 24], 'page');
  const hero = document.querySelector('.hero'), isLang = !!hero?.dataset.lang;
  if (hero) layer(hero, null, 'in lang');
  if (hero) new MutationObserver(() => draw(performance.now())).observe(hero, { attributes: true, attributeFilter: ['data-lang', 'data-vs'] });
  let last = 0;
  const tick = (t) => { if ((state.style === 'dither' || hero) && t - last > 110) { last = t; draw(t); } requestAnimationFrame(tick); };

  dark.addEventListener('change', () => { state.theme = root.dataset.theme = dark.matches ? 'dark' : 'light'; draw(performance.now()); });
  draw(performance.now());
  addEventListener('resize', () => draw(performance.now()));
  // the banner scrolls over the fixed pattern: redraw it on the next frame so the dots stay in place
  let queued = false;
  if (hero) addEventListener('scroll', () => { if (queued) return; queued = true; requestAnimationFrame(() => { queued = false; for (const l of layers) if (l.rgb === null) banner(l.cv, l.g, last / 9000); }); }, { passive: true });
  if (!still) requestAnimationFrame(tick);
})();

// footer, the same on every page; SITE_VERSION is the only place the version is written
const SITE_VERSION = '1.37.0';
(() => {
  const main = document.querySelector('main'); if (!main) return;
  const repo = 'https://github.com/Tanguy-SALMON/Low-Go-Fast';
  const col = (title, links, cls = '') => '<div class="' + cls + '"><b>' + title + '</b>' + links.map(([t, h]) => '<a href="' + h + '">' + t + '</a>').join('') + '</div>';
  const foot = document.createElement('footer'); foot.className = 'sitefoot';
  foot.innerHTML = '<div class="about"><b>gogogo.io</b><span>Bench for agentic programming. One backtest, 20 languages, timed on an Apple M1.</span><a class="ver" href="' + repo + '/blob/main/CHANGELOG.md">v' + SITE_VERSION + '</a></div>'
    + col('Explore', [['Agents', 'index.html'], ['Full ranking', 'ranking.html'], ['Languages', 'language.html'], ['The test', 'test.html'], ['Reproduce', 'reproduce.html'], ['Plugins', 'plugins.html'], ['Tips & tricks', 'tips.html']], 'two')
    + col('Data', [['JSON API', 'api/v1/index.json'], ['llms.txt', 'llms.txt'], ['Sitemap', 'sitemap.xml'], ['Candles', 'candles.zip']])
    + col('Project', [['Source on GitHub', repo], ['Report', repo + '/blob/main/REPORT.md'], ['Changelog', repo + '/blob/main/CHANGELOG.md']]);
  main.after(foot);
})();

// keyboard: every page works without a mouse; a panel at the bottom right shows the keys that apply right now
(() => {
  const top = document.querySelector('.top'); if (!top) return;
  const file = location.pathname.split('/').pop() || 'index.html';
  const PAGES = { h: ['index.html', 'Home'], r: ['ranking.html', 'Full ranking'], l: ['language.html', 'Languages'], t: ['test.html', 'The test'], p: ['reproduce.html', 'Reproduce'], g: ['plugins.html', 'Plugins'], i: ['tips.html', 'Tips'] };
  const ITEMS = '.col[data-n], button.bar, #strip a'; // what j and k walk through
  const groups = () => [...document.querySelectorAll('main .seg[role=group]')].filter((g) => g.querySelector('button'));
  const typing = (e) => e.target.closest?.('input, textarea, select, [contenteditable]');

  // sortable headers that only had a click
  const reach = () => { for (const th of document.querySelectorAll('#tbl th')) th.tabIndex = 0; };
  reach(); const tbl = document.getElementById('tbl'); if (tbl) new MutationObserver(reach).observe(tbl, { subtree: true, childList: true });
  addEventListener('keydown', (e) => {
    if ((e.key === 'Enter' || e.key === ' ') && e.target.matches?.('button.bar')) { // the ranking redraws its rows: keep the focus on the same one
      const i = [...document.querySelectorAll('button.bar')].indexOf(e.target);
      setTimeout(() => document.querySelectorAll('button.bar')[i]?.focus(), 0);
    }
    if (e.key === 'Enter' && e.target.matches?.('#tbl th')) { const i = e.target.dataset.c; e.target.click(); document.querySelector('#tbl th[data-c="' + i + '"]')?.focus(); }
  });

  const step = (dir) => {
    const all = [...document.querySelectorAll(ITEMS)].filter((x) => x.offsetParent); if (!all.length) return;
    const at = all.indexOf(document.activeElement);
    const marked = all.findIndex((x) => x.matches('[aria-current], [aria-pressed=true]')); // start where the page already is
    const next = all[at < 0 ? Math.max(0, marked) : (at + dir + all.length) % all.length];
    next.focus(); next.scrollIntoView({ block: 'nearest', inline: 'nearest' });
  };
  const cycle = (n) => {
    const g = groups()[n]; if (!g) return;
    const all = [...g.querySelectorAll('button')], at = all.findIndex((b) => b.getAttribute('aria-pressed') === 'true');
    all[(at + 1) % all.length].click();
  };

  const panel = document.createElement('aside'); panel.className = 'keyhelp'; panel.setAttribute('aria-label', 'Keyboard shortcuts');
  let open; try { open = localStorage.getItem('keys') !== 'closed'; } catch { open = true; }
  const here = () => {
    const f = document.activeElement, list = [];
    if (f?.matches?.('.col[data-n]')) list.push(['Enter', 'open the ' + f.dataset.n + ' page'], ['j k', 'next / previous column']);
    else if (f?.matches?.('button.bar')) list.push(['Enter', 'show its details'], ['j k', 'next / previous row']);
    else if (f?.matches?.('#tbl th, #atbl th button')) list.push(['Enter', 'sort by this column'], ['Tab', 'next column']);
    else if (f?.closest?.('.pin')) list.push(['Enter', 'open the link in a new tab'], ['Tab', 'next link']);
    else if (document.querySelector(ITEMS)) list.push(['j k', file === 'language.html' ? 'move along the languages' : 'walk through the chart']);
    if (file === 'language.html') list.push(['← →', 'previous / next language'], ['c', 'compare with']);
    const g = groups(); ['m', 's'].forEach((key, i) => { if (g[i]) list.push([key, 'change ' + (g[i].getAttribute('aria-label') || 'view').toLowerCase()]); });
    return list;
  };
  let awake = true, idle; // like a notification: folds away after 10 s without a key
  const wake = () => { clearTimeout(idle); awake = true; idle = setTimeout(() => { awake = false; show(); }, 10000); };
  const show = () => {
    const full = open && awake, rows = full ? [...here(), ['/', 'find a language'], ...Object.entries(PAGES).filter(([, [u]]) => u !== file).map(([k, [, name]]) => [k, name]), ['?', 'hide this help']] : [['?', 'keyboard help']];
    panel.replaceChildren(...rows.map(([k, what]) => { const row = document.createElement('div'), kbd = document.createElement('kbd'); kbd.textContent = k; row.append(kbd, what); return row; }));
    panel.classList.toggle('closed', !full);
  };
  addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && e.target.matches?.('select')) e.target.blur();
    if (e.metaKey || e.ctrlKey || e.altKey || typing(e)) return;
    const k = e.key, folded = !awake; wake();
    if (k === '?') { open = folded ? true : !open; try { localStorage.setItem('keys', open ? 'open' : 'closed'); } catch { /* this page only */ } show(); }
    else if (k === 'j' || k === 'k') step(k === 'j' ? 1 : -1);
    else if (PAGES[k] && PAGES[k][0] !== file) location.href = PAGES[k][0];
    else if (k === 'm' || k === 's') { cycle(k === 'm' ? 0 : 1); show(); }
    else if (k === 'c' && document.getElementById('vs')) { e.preventDefault(); document.getElementById('vs').focus(); }
    else if (k === 'Escape') document.activeElement?.blur?.();
    show();
  });
  addEventListener('focusin', show); addEventListener('focusout', () => setTimeout(show));
  document.body.append(panel); wake(); show();
})();

// hover on the charts: the pointed language stands out in every chart of the page, the others fade, and a card follows the pointer
(() => {
  const ITEMS = '.col[data-n], .bars .bar, button.bar, #strip a';
  const nameOf = (e) => e.dataset.n || (e.closest('#strip') && e.title) || e.querySelector('.nm')?.textContent.trim() || e.querySelector('.who')?.lastChild?.textContent.trim();
  const textOf = (e) => e.querySelector('.val, .v')?.textContent.trim() || '';
  const number = (s) => parseFloat(s.replace(/,/g, ''));
  const tip = document.createElement('div'); tip.className = 'tip'; tip.hidden = true; document.body.append(tip);
  const clear = () => { tip.hidden = true; for (const e of document.querySelectorAll('.hl, .has-hl')) e.classList.remove('hl', 'has-hl'); };
  const light = (name) => {
    for (const e of document.querySelectorAll(ITEMS + ', #atbl tbody tr, #tbl tbody tr')) {
      const n = e.matches('tr') ? e.cells[0].textContent.trim().replace(/^.(?=[A-Z])/, (m) => e.querySelector('.ico') ? '' : m) : nameOf(e);
      if (e.closest('#strip')) { e.classList.toggle('hl', n === name); continue; } // the header strip never fades
      const same = e.matches('tr') ? e.cells[0].textContent.trim().endsWith(name) && (name !== 'C' || !/Objective/.test(e.cells[0].textContent)) : n === name;
      e.classList.toggle('hl', same); e.parentElement.classList.add('has-hl');
    }
  };
  // the card: every figure of the language, the one of the pointed chart marked, and where it stands there
  const make2 = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };
  const card = (item) => {
    const name = nameOf(item), strip = !!item.closest('#strip'), box = item.parentElement;
    const known = typeof SPEED !== 'undefined' && SPEED.find((r) => r[0] === name);
    const size = (typeof SIZE !== 'undefined' && SIZE.find((r) => r[0] === name)) || [];
    const fmtN = (v, unit) => (v == null ? 'n/a' : v.toLocaleString('en') + unit);
    const head = make2('div', 'head'), icon = item.querySelector('.ico')?.cloneNode(true), who = make2('div');
    who.append(make2('b', null, name), make2('span', null, typeof VERSION !== 'undefined' ? VERSION[name] : ''));
    if (icon) head.append(icon); head.append(who);
    const parts = [head];
    if (known) {
      const ranked = SPEED.filter((r) => !r[4]).map((r) => r[1]).sort((a, b) => a - b), c = SPEED.find((r) => r[0] === 'C');
      const title = item.closest('section')?.querySelector('h2')?.textContent || '';
      const dl = make2('dl');
      for (const [k, v, mark] of [['1 thread', fmtN(known[1], ' s'), /one thread|1 thread/i], ['8 threads', fmtN(known[2], ' s'), /8 threads/i], ['Memory', fmtN(size[3], ' MB'), /memory/i],
        ['Binary', fmtN(size[2], ' KB'), /big/i], ['Source', fmtN(size[1], ' lines'), /code|lines/i], ['Clean build', fmtN(size[4], ' s'), /build/i]]) {
        const on = !strip && mark.test(title); dl.append(make2('dt', on ? 'on' : null, k), make2('dd', on ? 'on' : null, v));
      }
      parts.push(dl, make2('p', 'rank', (known[4] ? 'not ranked' : '#' + (ranked.indexOf(known[1]) + 1) + ' of ' + ranked.length + ' on speed') + ' · ' + (name === 'C' ? 'the reference' : (known[1] / c[1]).toFixed(2) + 'x the time of C')));
    } else {
      parts.push(make2('p', 'rank', textOf(item)));
    }
    if (!strip && !item.matches('button.bar') && textOf(item) && box) { // the full ranking also lists unranked rows: its own rank column says it
      const values = [...box.children].filter((x) => x.matches(ITEMS)).map((x) => number(textOf(x))).filter((x) => !Number.isNaN(x)).sort((a, b) => a - b), v = number(textOf(item));
      if (!Number.isNaN(v)) parts.push(make2('p', null, '#' + (values.indexOf(v) + 1) + ' of ' + values.length + ' in this chart'));
    }
    if (typeof TAGLINE !== 'undefined' && TAGLINE[name]) parts.push(make2('p', 'why', TAGLINE[name][TAGLINE[name].use]));
    if (document.getElementById('vs') && name !== document.getElementById('name')?.textContent) parts.push(make2('p', 'go', strip ? 'Click to open this page' : 'Click to select it'));
    tip.style.setProperty('--hc', item.style.getPropertyValue('--hc')); tip.replaceChildren(...parts); tip.hidden = false;
  };
  const place = (x, y) => { tip.style.left = Math.min(x + 16, innerWidth - tip.offsetWidth - 8) + 'px'; tip.style.top = Math.min(y + 16, innerHeight - tip.offsetHeight - 8) + 'px'; };
  const over = (target, x, y) => {
    const item = target.closest?.(ITEMS), row = target.closest?.('#atbl tbody tr, #tbl tbody tr');
    if (!item && !row) return clear();
    const name = item ? nameOf(item) : row.cells[0].textContent.trim().replace(/^[BKSMG](?=Blood|Kujo|Sweat|MoonBit|Grace)/, '');
    light(name);
    const colour = typeof LOOK !== 'undefined' && LOOK[name]?.[0];
    if (colour) for (const e of document.querySelectorAll('.hl')) e.style.setProperty('--hc', colour);
    if (item && !item.matches('.col[data-n]')) { card(item); place(x, y); } else tip.hidden = true;
  };
  // a click keeps the coloured border on that language in every chart; a second click on a column opens its page
  let pinned = null;
  const rowName = (row) => row.cells[0].textContent.trim().replace(/^[BKSMG](?=Blood|Kujo|Sweat|MoonBit|Grace)/, '');
  const pin = () => {
    for (const e of document.querySelectorAll(ITEMS + ', #atbl tbody tr, #tbl tbody tr')) {
      if (e.closest('#strip')) continue;
      const on = !!pinned && (e.matches('tr') ? rowName(e) : nameOf(e)) === pinned;
      e.classList.toggle('pin', on);
      if (on && typeof LOOK !== 'undefined' && LOOK[pinned]) e.style.setProperty('--hc', LOOK[pinned][0]);
    }
  };
  if (!document.getElementById('pick')) {
    addEventListener('click', (e) => { // capture phase: runs before a column opens its page
      const item = e.target.closest?.(ITEMS), row = e.target.closest?.('#atbl tbody tr, #tbl tbody tr');
      if ((item || row) && !item?.closest('#strip') && !e.target.closest('a[href]')) {
        const name = item ? nameOf(item) : rowName(row), column = item?.matches('.col[data-n]');
        if (column && pinned !== name) e.stopPropagation();
        pinned = pinned === name && !column ? null : name;
      } else if (!e.target.closest('a, button, input, select, label, th')) pinned = null;
      setTimeout(pin); // after the page has redrawn its charts
    }, true);
    addEventListener('keydown', (e) => { if (e.key === 'Escape') { pinned = null; pin(); } });
  }
  addEventListener('pointerover', (e) => { if (e.pointerType === 'mouse') over(e.target, e.clientX, e.clientY); });
  addEventListener('pointermove', (e) => { if (!tip.hidden) place(e.clientX, e.clientY); }, { passive: true });
  addEventListener('focusin', (e) => { const r = e.target.getBoundingClientRect(); over(e.target, r.right - 40, r.top); });
  document.addEventListener('pointerleave', clear); addEventListener('scroll', () => { tip.hidden = true; }, { passive: true });
  // on a language page, a click on a bar selects that language
  addEventListener('click', (e) => {
    const item = e.target.closest?.('.bars .bar'), pick = document.getElementById('pick'); if (!item || !pick) return;
    const option = [...pick.options].find((o) => o.textContent === nameOf(item)); if (!option) return;
    clear(); pick.value = option.value; pick.dispatchEvent(new Event('change', { bubbles: true }));
  });
})();

// top bar: hides while reading down, comes back after a real scroll up (not at the first nudge) or at the top of the page
(() => {
  const top = document.querySelector('.top'); if (!top) return;
  const BACK = 240; // pixels of upward scroll before it shows again
  let last = scrollY, up = 0;
  addEventListener('scroll', () => {
    const y = Math.max(0, scrollY), dy = y - last; last = y;
    up = dy < 0 ? up - dy : 0;
    if (y <= top.offsetHeight || up > BACK) top.classList.remove('away');
    else if (dy > 0) top.classList.add('away');
  }, { passive: true });
})();
