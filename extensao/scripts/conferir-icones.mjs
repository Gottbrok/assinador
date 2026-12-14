#!/usr/bin/env node
/**
 * Confere os ícones DEFINITIVOS da extensão (`icones/16.png` a `icones/128.png`): o escudo do uShield,
 * a marca da D2, desenhado a partir das fontes em `docs/lojas/fonte/` (F7a). Eles são arte versionada,
 * não saem de gerador no build, e o build só os copia (arquivo que falta é erro, nunca recuo).
 *
 * Até a F7a este passo regerava os ícones PROVISÓRIOS (um visto num quadrado escuro) e exigia o
 * repositório igual a eles; com a marca definitiva, o que importa conferir é que cada um existe, é PNG
 * e tem o tamanho que o nome promete, porque o manifesto os declara por tamanho e a loja recusa ícone
 * de tamanho errado.
 *
 * Uso: node scripts/conferir-icones.mjs
 */
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const aqui = dirname(fileURLToPath(import.meta.url));
const pasta = resolve(aqui, '..', 'icones');
const ASSINATURA_PNG = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);

let falhas = 0;
for (const tamanho of [16, 32, 48, 128]) {
  const caminho = resolve(pasta, `${tamanho}.png`);
  let bytes;
  try {
    bytes = readFileSync(caminho);
  } catch {
    console.error(`ícone ausente: icones/${tamanho}.png`);
    falhas++;
    continue;
  }
  if (bytes.length < 24 || !bytes.subarray(0, 8).equals(ASSINATURA_PNG) || bytes.toString('ascii', 12, 16) !== 'IHDR') {
    console.error(`icones/${tamanho}.png não é PNG`);
    falhas++;
    continue;
  }
  const largura = bytes.readUInt32BE(16);
  const altura = bytes.readUInt32BE(20);
  if (largura !== tamanho || altura !== tamanho) {
    console.error(`icones/${tamanho}.png tem ${largura}x${altura}, e devia ter ${tamanho}x${tamanho}`);
    falhas++;
    continue;
  }
  console.log(`icones/${tamanho}.png: ${largura}x${altura}`);
}
process.exit(falhas === 0 ? 0 : 1);
