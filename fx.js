'use strict';
(() => {
  const make = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text) e.textContent = text; return e; };
  // card spotlight: a soft light follows the pointer; delegated, so redrawn cards get it too
  document.addEventListener('pointermove', (e) => {
    const c = e.target.closest?.('.card:not(.hero)'); if (!c) return;
    const r = c.getBoundingClientRect(); c.classList.add('spot');
    c.style.setProperty('--mx', (e.clientX - r.left) / r.width * 100 + '%'); c.style.setProperty('--my', (e.clientY - r.top) / r.height * 100 + '%');
  });
  // background ripple: a click on the banner sends a wave through a grid of cells
  const hero = document.querySelector('.hero');
  if (hero) {
    const grid = make('div', 'ripple'); grid.setAttribute('aria-hidden', 'true');
    const cols = () => Math.max(1, Math.floor(grid.clientWidth / 44));
    hero.prepend(grid);
    for (let i = 0; i < Math.ceil(hero.clientHeight / 44 + 1) * cols(); i++) grid.append(make('i'));
    grid.addEventListener('click', (e) => {
      const at = [...grid.children].indexOf(e.target); if (at < 0) return;
      const n = cols();
      [...grid.children].forEach((cell, i) => { cell.classList.remove('on'); cell.style.setProperty('--d', Math.hypot(i % n - at % n, Math.floor(i / n) - Math.floor(at / n)) * 55 + 'ms'); });
      void grid.offsetWidth;
      for (const cell of grid.children) cell.classList.add('on');
    });
  }
  // notch: one floating bar that drives the charts' own buttons
  const groups = [['Speed', '#mode button'], ['Agents', '#am button'], ['Extremes', '#ext button']].filter(([, q]) => document.querySelector(q));
  if (!groups.length) return;
  const bar = make('nav', 'notch glass'), tray = make('div', 'tray glass'); bar.setAttribute('aria-label', 'Chart controls'); tray.hidden = true;
  let open = null;
  const close = () => { tray.hidden = true; open = null; for (const b of bar.querySelectorAll(':scope > button')) b.setAttribute('aria-expanded', 'false'); };
  for (const [label, query] of groups) {
    const b = make('button', '', label); b.type = 'button'; b.setAttribute('aria-expanded', 'false');
    b.addEventListener('click', () => {
      if (open === label) return close();
      close(); open = label; b.setAttribute('aria-expanded', 'true'); tray.hidden = false;
      tray.replaceChildren(...[...document.querySelectorAll(query)].map((real) => {
        const o = make('button', '', real.textContent); o.type = 'button'; o.setAttribute('aria-pressed', real.getAttribute('aria-pressed'));
        o.addEventListener('click', () => { real.click(); real.closest('section').scrollIntoView({ behavior: 'smooth', block: 'start' }); close(); });
        return o;
      }));
    });
    bar.append(b);
  }
  bar.append(tray); document.body.append(bar);
  addEventListener('keydown', (e) => { if (e.key === 'Escape') close(); });
  addEventListener('pointerdown', (e) => { if (!bar.contains(e.target)) close(); });
})();
