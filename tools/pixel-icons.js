// Redraws icons/*.svg as hard pixels on a 16x16 grid. Source drawings (simple-icons) are in git history before 1.2.0.
// node tools/pixel-icons.js <path to playwright> <chromium executable>
const fs = require('fs'), [pw, exe] = process.argv.slice(2);
(async () => {
  const b = await require(pw).chromium.launch({ executablePath: exe }), p = await b.newPage();
  for (const f of fs.readdirSync('icons').filter((n) => n.endsWith('.svg'))) {
    const src = fs.readFileSync('icons/' + f, 'utf8'); if (src.includes('data-pixel')) continue;
    const rects = await p.evaluate(async (svg) => {
      const N = 16, img = new Image(); img.src = 'data:image/svg+xml,' + encodeURIComponent(svg.replace('<svg', '<svg width="256" height="256"')); await img.decode();
      const c = document.createElement('canvas'); c.width = c.height = 256; const g = c.getContext('2d'); g.drawImage(img, 0, 0, 256, 256);
      const d = g.getImageData(0, 0, 256, 256).data, S = 256 / N; let out = '';
      for (let y = 0; y < N; y++) for (let x = 0, run = 0; x <= N; x++) {
        let a = 0; if (x < N) for (let j = 0; j < S; j++) for (let i = 0; i < S; i++) a += d[((y * S + j) * 256 + x * S + i) * 4 + 3];
        if (x < N && a / (S * S) > 100) run++; else if (run) { out += `<rect x="${x - run}" y="${y}" width="${run}" height="1"/>`; run = 0; }
      }
      return out;
    }, src);
    if (!rects) throw new Error('empty icon ' + f);
    fs.writeFileSync('icons/' + f, `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16" shape-rendering="crispEdges" data-pixel="">${rects}</svg>\n`);
  }
  await b.close();
})();
