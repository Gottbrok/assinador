const { chromium } = require('/home/cairo/assinador/extensao/node_modules/@playwright/test');
(async () => {
  const b = await chromium.launch({ executablePath: '/usr/bin/google-chrome', headless: true });
  const p = await b.newPage({ viewport: { width: 440, height: 280 }, deviceScaleFactor: 1 });
  await p.goto('http://127.0.0.1:8765/promo.html'); await p.waitForTimeout(400);
  await p.screenshot({ path: process.argv[2] + '/promo-440x280.png' });
  await b.close(); console.log('ok');
})();
