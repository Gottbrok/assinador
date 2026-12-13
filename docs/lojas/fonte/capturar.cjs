const { chromium } = require('/home/cairo/assinador/extensao/node_modules/@playwright/test');
(async () => {
  const b = await chromium.launch({ executablePath: '/usr/bin/google-chrome', headless: true });
  const ctx = await b.newContext({ viewport: { width: 1280, height: 800 }, deviceScaleFactor: 1, colorScheme: 'light', locale: 'pt-BR' });
  for (const cena of ['confirmar', 'permitir', 'verificacao', 'opcoes']) {
    const p = await ctx.newPage();
    p.on('pageerror', (e) => console.log(cena, 'ERRO', e.message));
    await p.goto(`http://127.0.0.1:8765/cena.html?cena=${cena}`);
    const fr = p.frameLocator('#janela');
    await p.waitForTimeout(600);
    await p.locator('#janela').focus();
    if (cena === 'confirmar' || cena === 'verificacao') {
      await fr.locator('#pin').fill('123456', { timeout: 3000 }).catch((e) => console.log(cena, 'pin', e.message));
    }
    await p.waitForTimeout(1200);
    await p.screenshot({ path: `${process.argv[2]}/captura-${cena}.png` });
    await p.close();
  }
  await b.close();
  console.log('ok');
})();
