// og.png (1200x630): node tools/make-og.js <path to playwright> <chromium executable>
const path = require('path'), [pw, exe] = process.argv.slice(2);
(async () => {
  const b = await require(pw).chromium.launch({ executablePath: exe }), p = await b.newPage({ viewport: { width: 1200, height: 630 } });
  await p.goto('file://' + path.resolve('test.html')); await p.evaluate(() => document.fonts.ready);
  await p.evaluate(() => {
    document.documentElement.removeAttribute('data-style');
    document.body.innerHTML = '<canvas width="400" height="210" style="position:fixed;inset:0;width:1200px;height:630px;image-rendering:pixelated"></canvas><div style="position:relative;padding:70px 80px;color:#fff"><img src="logo.svg" style="width:96px;height:96px;image-rendering:pixelated"><div style="font-size:88px;line-height:110px;margin-top:24px">Go Low Go Fast</div><div style="font-size:33px;margin-top:8px">Which language is best for AI agents?</div><div style="font-size:22px;margin-top:8px;color:#ffc53d">One backtest, 19 languages</div></div>';
    document.body.style.cssText = 'margin:0;background:#16100e;overflow:hidden;display:block';
    const g = document.querySelector('canvas').getContext('2d'), B = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5], S = ['#16100e', '#3b1204', '#8a1c00', '#d63a00', '#ff6700', '#ff9900'];
    for (let y = 0; y < 210; y++) for (let x = 0; x < 400; x++) {
      const t = Math.max(0, 1 - Math.hypot((x - 400) / 330, (y - 210) / 230)) * (S.length - 1), i = Math.min(S.length - 2, Math.floor(t));
      g.fillStyle = S[t - i > (B[(y % 4) * 4 + x % 4] + .5) / 16 ? i + 1 : i]; g.fillRect(x, y, 1, 1);
    }
  });
  await p.waitForTimeout(600); await p.screenshot({ path: 'og.png' }); await b.close();
})();
