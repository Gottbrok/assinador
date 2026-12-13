(function () {
  if (window.top === window && !location.pathname.endsWith('.html')) return;
  const x = new XMLHttpRequest(); x.open('GET', '/_locales/pt_BR/messages.json', false); x.send();
  const msgs = JSON.parse(x.responseText);
  const getMessage = (k, subs) => {
    const m = msgs[k]; if (!m) return '';
    const lista = subs === undefined ? [] : Array.isArray(subs) ? subs : [subs];
    return m.message.replace(/\$([A-Za-z0-9_]+)\$/g, (_, nome) => {
      const p = m.placeholders && (m.placeholders[nome] || m.placeholders[nome.toLowerCase()]);
      if (!p) return '';
      return p.content.replace(/\$(\d)/g, (_, n) => lista[Number(n) - 1] ?? '');
    }).replace(/\$\$/g, '$');
  };
  const cena = (window.top.__CENA__) || {};
  const armazenado = cena.armazenado || {};
  window.chrome = {
    runtime: {
      id: 'assinador-ushield',
      getManifest: () => ({ version: '1.0.0' }),
      sendMessage: async (m) => {
        if (m.tipo === 'dados-da-janela') return { estado: 'pronto', dados: cena.dados };
        if (m.tipo === 'versoes') return { nativo: { versao: '1.0.0', plataforma: cena.plataforma || 'linux/amd64' } };
        return null;
      },
    },
    i18n: { getMessage, getUILanguage: () => 'pt-BR' },
    storage: {
      local: { get: async (k) => (k === null ? armazenado : (k in armazenado ? { [k]: armazenado[k] } : {})), set: async () => {}, remove: async () => {} },
      onChanged: { addListener() {} },
    },
    permissions: {},
  };
})();
