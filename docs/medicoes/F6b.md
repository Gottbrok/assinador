# Medições da F6b

Cada medição tem data, equipamento e quem mediu. O que não foi medido fica marcado como pendente,
nunca presumido.

## Medido

**2026-09-26 · Claude, sem Windows**

- **Os scripts** (`empacotar.ps1` e `testar-instalador.ps1`) passam na análise de sintaxe do
  PowerShell 7.6.6 para Linux. As funções dele, carregadas pela árvore de sintaxe com o COM do
  Windows Installer trocado por um falso, devolvem as consultas ao MSI com zero, uma e duas linhas e
  os produtos relacionados com zero, um e dois; o msiexec que responde 1618 é repetido, e o que falha
  mostra o trecho do log em volta do "Return value 3"; a pasta-mãe sai como ausente, vazia ou com
  conteúdo (arquivo oculto conta); e a tolerância à chave-mãe vazia apagada pela regra do Windows
  Installer não deixa passar nome parecido nem valor alheio. A conversa com o programa pelo quadro de
  native messaging, com `--parent-window=0`, contra o programa `dev` do Linux, devolveu o olá com o
  `id` pedido e a versão do programa; um programa que sai sem responder reprova com o erro padrão
  dele.
- **A vírgula na saída de função** (achado da auditoria): no PowerShell 7, uma coleção que sai de
  função é desenrolada (a vazia vira `$null`), e `, $x` a entrega inteira, vazia, de um ou de vários
  elementos; `@(função)` a embrulha de novo num array de um elemento só. Medido com coleções .NET,
  que o PowerShell trata como os objetos COM enumeráveis.
- **O gerador de manifestos com `-relativo`** escreve `"path": "assinador.exe"` nos dois manifestos
  e aceita só o nome de um `.exe` em lista branca: recusa pasta, `..`, os dois separadores, letra de
  unidade (`C:assinador.exe` é relativo à pasta corrente da unidade, e não à do manifesto), espaço e
  ponto no fim, nome de dispositivo (`nul.exe`, `COM1.exe`), caractere proibido e de controle.
  Compila para `windows/amd64` e `windows/arm64`.
- **O WiX 5.0.2** roda no .NET 8.0.31 (`rollForward: Major` no `wix.runtimeconfig.json`, sobre o
  `net6.0`). Fora do Windows o `wix build` para nos caminhos (`WIX0389` no nome das pastas, `WIX0027`
  na origem dos arquivos) e, sem eles, no `msi.dll`. Uma variante do `.wxs` sem as pastas e os
  arquivos, compilada até o intermediário pós-link (`-outputtype intermediatepostlink`) nos quatro
  casos (por usuário e por máquina, x64 e arm64), mostra as tabelas:
  - o por usuário sem `ALLUSERS` e com Word Count 10 (o bit de "privilégio elevado não exigido" mais
    o comprimido); o por máquina com `ALLUSERS=1` e Word Count 2;
  - o template `x64;1046` e `Arm64;1046`, e o `InstallerVersion` 500, que basta para o arm64;
  - a `ProgramFiles6432Folder` vira `ProgramFiles64Folder`, e o componente é de 64 bits;
  - sem `<Feature>`, o WiX 5 cria a feature padrão sozinho;
  - a linha de atualização sem idioma (`IgnoreLanguage`) e com a versão máxima inclusiva
    (`AllowSameVersionUpgrades`), e a remoção da versão anterior depois do `InstallValidate`;
  - o resumo do pacote em português, na página de código 1252.
  Validar (os ICE, pelo `wix msi validate` do `empacotar.ps1`) e instalar só o Windows faz: é do CI.

**2026-09-28 · o primeiro CI da F6b (run 36360600092 do GitHub Actions, no `main` em `3bb1ccc`, sem
leitora nem cartão; executor administrador)**

- **`windows-latest` (x64) e `windows-11-arm` (arm64), os dois verdes.** Os quatro MSI montados e
  validados pelos ICE sem erro nenhum, só com os avisos previstos: três ICE91 no por usuário (os
  arquivos no perfil) e um ICE61 em cada MSI (a mesma versão atualiza, de propósito).
- **O `testar-instalador.ps1` verde nos dois escopos e nas duas arquiteturas:** a estrutura conferida
  (no por usuário, nada exige elevação, todo valor em `HKCU`, nenhuma pasta de máquina); a 0.0.1
  instalada (o programa informa `0.0.1`) e a 0.1.7 por cima dela (o produto na versão do MSI, um só
  com o UpgradeCode, e o programa informando `1.0.0`), em `%LOCALAPPDATA%\Programs\Assinador uShield`
  e em `C:\Program Files\Assinador uShield`; o olá respondido pelo programa instalado, achado pelo
  manifesto como o Chrome o acha (`windows-amd64` e `windows-arm64`); e a desinstalação sem sobra de
  arquivo, pasta ou chave. As chaves-mãe que o MSI criou sumiram com ele, como a documentação da
  tabela Registry diz, e a tolerância à chave vazia que já existia não precisou agir.
- Os MSI estão no artefato `assinador-dev-windows-amd64` (e `-arm64`) desse run, para o teste manual.

## Pendente

- [ ] **Windows 10 e 11, com o Cairo**, junto do gate da F6a:
  - o MSI por usuário, baixado do artefato, instala numa conta SEM administrador, sem pedido de
    elevação, e também numa conta com acento no nome (o caminho do perfil entra no manifesto que o
    navegador lê); anotar o que o SmartScreen mostra no MSI sem assinatura (para comparar com o
    assinado da F6b-ii);
  - com a extensão de desenvolvimento, a página de teste encontra o programa no Chrome, no Edge e no
    Firefox (o olá e a lista de certificados);
  - a versão nova por cima da anterior mantém tudo funcionando, e a desinstalação por
    "Configurações, Aplicativos" não deixa a pasta nem as chaves;
  - o MSI por máquina por `msiexec /i ... /qn` num prompt de administrador, e os navegadores de
    outra conta do mesmo computador encontram o programa.
- [ ] **F6b-ii, com o certificado de assinatura de código:** Authenticode com carimbo do tempo no
      `.exe` e no `.msi`, no CI; `signtool verify /pa` aceita os dois; o SmartScreen no primeiro
      download do MSI assinado, com captura. O CI está pronto e desligado (2026-12-14): os jobs
      `windows-*` do `release.yml`, o `assinar.sh` e o `conferir-assinatura.ps1`. Para ligar, nesta ordem:
  1. Comprar na SSL.com o **OV Code Signing** com **eSigner Cloud Signing**, plano anual **Tier 1**
     (240 assinaturas por ano; cada release gasta seis: dois `.exe` e quatro MSI), em nome de KNOW
     FOREVER TECNOLOGIA LTDA, e passar pela validação (a ligação de confirmação vai a um telefone
     listado da empresa).
  2. Emitido o certificado, inscrevê-lo no eSigner escolhendo o **aplicativo de OTP** como segundo
     fator: a SSL.com mostra o QR e o segredo em texto. O segredo em texto é o `ESIGNER_TOTP`; guarde-o
     também no aplicativo de OTP do celular. O ID da credencial aparece na página do pedido (eSigner
     Credential ID).
  3. No GitHub, em Settings, Environments, `release`, os quatro segredos: `ESIGNER_USUARIO` (o
     usuário da conta da SSL.com), `ESIGNER_SENHA`, `ESIGNER_CREDENCIAL` e `ESIGNER_TOTP`. 🚫 Nunca
     entre os segredos do repositório.
  4. Em Settings, Secrets and variables, Actions, Variables, a variável `ASSINADOR_WINDOWS` com o valor
     `sim`.
  5. A próxima tag de release monta e assina os quatro MSI. O Cairo aprova TRÊS vezes o ambiente
     `release`: a assinatura dos programas, a dos MSI e o `publicar`.
  6. No Windows: o MSI baixado da release mostra "Editor verificado: KNOW FOREVER TECNOLOGIA LTDA" na
     janela do UAC (o por máquina) e nas propriedades do arquivo, aba Assinaturas Digitais; captura do
     SmartScreen no primeiro download.
- [ ] **Na publicação:** as chaves de extensão externa (`Software\Google\Chrome\Extensions\<id>` com
      o `update_url` da loja) fazem o Chrome e o Edge oferecerem a extensão depois do MSI? Precisa do
      ID da loja. E o MSI de produção por máquina não substitui um por usuário de desenvolvimento que
      tenha ficado instalado (o Chrome e o Edge leem `HKCU` antes de `HKLM`): decidir ali como tratar.
