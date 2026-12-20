import { describe, expect, it } from 'vitest';

import { alturaParaCaber, caberNoConteudo, type JanelasDoNavegador } from '../src/janela';

describe('a janela cresce até o conteúdo caber', () => {
  it('cresce o que falta, e não mexe quando já cabe', () => {
    expect(alturaParaCaber({ conteudo: 620, visivel: 520, alturaDaJanela: 560, maxima: 1000 })).toBe(660);
    expect(alturaParaCaber({ conteudo: 500, visivel: 520, alturaDaJanela: 560, maxima: 1000 })).toBeNull();
    expect(alturaParaCaber({ conteudo: 520, visivel: 520, alturaDaJanela: 560, maxima: 1000 })).toBeNull();
  });

  it('para no teto da tela, e não encolhe quando o teto é menor que a janela', () => {
    expect(alturaParaCaber({ conteudo: 2000, visivel: 520, alturaDaJanela: 560, maxima: 900 })).toBe(900);
    expect(alturaParaCaber({ conteudo: 2000, visivel: 520, alturaDaJanela: 560, maxima: 500 })).toBeNull();
  });

  it('pede ao navegador só a altura, da própria janela', async () => {
    const pedidos: Array<[number, { height: number }]> = [];
    const janelas: JanelasDoNavegador = {
      getCurrent: async () => ({ id: 7, height: 560 }),
      update: async (id, mudanca) => {
        pedidos.push([id, mudanca]);
      },
    };
    await caberNoConteudo(janelas, () => ({ conteudo: 600, visivel: 520, maxima: 1000 }));
    expect(pedidos).toEqual([[7, { height: 640 }]]);
  });

  it('falha da API não derruba a janela', async () => {
    const janelas: JanelasDoNavegador = {
      getCurrent: async () => {
        throw new Error('sem janela');
      },
      update: async () => undefined,
    };
    await expect(caberNoConteudo(janelas, () => ({ conteudo: 600, visivel: 520, maxima: 1000 }))).resolves.toBeUndefined();
  });
});
