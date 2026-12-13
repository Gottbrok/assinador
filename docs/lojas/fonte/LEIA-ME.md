# Imagens das lojas

As capturas (1280 x 800), o bloco promocional (440 x 280) e o ícone da loja (128 x 128) em `docs/lojas/`
saem daqui (2026-12-13). As janelas são as páginas REAIS da extensão (`extensao/dist/chrome`), com os
dados de exemplo da cena no lugar do fundo da extensão (`stub.js` substitui a API `chrome` só nas
páginas servidas por HTTP). Nenhum dado é de pessoa real.

Os ícones da extensão (`extensao/icones/`) saem do escudo do uShield,
`ushield/public/marca/ushield-icone.svg`, por `icones.cjs` (sharp).

Para refazer:

1. `cd extensao && npm run build`, copiar `dist/chrome` para uma pasta, junto de `cena.html`,
   `promo.html`, `stub.js` e do `ushield-icone.svg`, e inserir `<script src="stub.js"></script>` antes do
   script de `confirmar.html`, `permitir.html` e `opcoes.html`.
2. Servir a pasta (`python3 -m http.server 8765 --bind 127.0.0.1`).
3. `node capturar.cjs <saida>` e `node promo.cjs <saida>`; converter para RGB (as lojas recusam alfa).
