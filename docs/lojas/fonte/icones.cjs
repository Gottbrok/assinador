const sharp = require('/home/cairo/confidata/node_modules/sharp');
const fs = require('fs');
const svg = fs.readFileSync('/home/cairo/ushield/public/marca/ushield-icone.svg');
const saida = process.argv[2];
(async () => {
  // O SVG já tem respiro (~10%); a Chrome Web Store pede arte de ~96 px num quadro de 128 com margem transparente.
  for (const [tam, arte] of [[16, 16], [32, 32], [48, 46], [128, 112]]) {
    const img = await sharp(svg, { density: 600 }).resize(arte, arte, { fit: 'contain', background: { r: 0, g: 0, b: 0, alpha: 0 } }).png().toBuffer();
    const pad = Math.floor((tam - arte) / 2);
    await sharp({ create: { width: tam, height: tam, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } } })
      .composite([{ input: img, left: pad, top: pad }]).png({ compressionLevel: 9 }).toFile(`${saida}/${tam}.png`);
  }
  console.log('ok');
})();
