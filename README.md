# Assinador

Componente para assinar com certificado digital A3 (token ou cartão ICP-Brasil) a partir do
navegador, sem que a chave saia do dispositivo da pessoa.

É formado por um programa nativo (Windows, Linux e, depois, macOS) e uma extensão para Chrome, Edge e
Firefox. A página nunca fala com o cartão: ela pede à extensão, que pede ao programa, que só assina um
resumo acompanhado de um bilhete emitido pelo servidor que preparou o documento. A janela de
confirmação da extensão mostra à pessoa o documento verdadeiro antes de pedir o PIN.

O programa não abre porta de rede, não acessa a internet e não guarda o PIN.

Em construção. Licença Apache-2.0.

## Estrutura

| Pasta | O que é |
|---|---|
| `nativo/` | O programa, em Go. `cmd/assinador` (modos host, módulo e diagnóstico), `cmd/manifestos` (os manifestos dos navegadores) e os pacotes de `internal/` |
| `extensao/` | A extensão para Chrome, Edge e Firefox: a ponte da página, a permissão por endereço, a janela de confirmação e as opções. Ver [`extensao/README.md`](extensao/README.md) e [`extensao/PRIVACIDADE.md`](extensao/PRIVACIDADE.md) |
| `protocolo/` | [`PROTOCOLO.md`](protocolo/PROTOCOLO.md), as chaves públicas de produção, a chave pública da extensão de desenvolvimento e as fixtures do bilhete |
| `instaladores/linux/` | O `.deb` e o `.rpm` (`empacotar.sh`) e a prova deles em contêiner (`testar-pacotes.sh`) |
| `instaladores/windows/` | Os MSI por usuário e por máquina (`Assinador.wxs`, montado pelo `empacotar.ps1`) e a prova deles no Windows (`testar-instalador.ps1`) |
| `ferramentas/` | Prova e medição (F0), o `host-teste`, que fala com o programa como a extensão e serve a página de teste da extensão (`servir`), e o `registrar-windows.ps1`, que registra o programa de desenvolvimento no Windows antes do MSI. Nunca vai para release |
| `docs/medicoes/` | O que foi medido com cartão real, com data e equipamento |

O nome visível é **Assinador uShield**. A segurança do programa está em [`SECURITY.md`](SECURITY.md).
Para quem atende o chamado de quem não consegue assinar, cada código de erro e cada aviso do
diagnóstico, com a causa e o que fazer, está em [`docs/SUPORTE.md`](docs/SUPORTE.md). O que as lojas de
extensão pedem, com os textos prontos, está em [`docs/LOJAS.md`](docs/LOJAS.md), e a política de
privacidade que elas publicam é `https://ushield.app/componente/privacidade`.

## Compilar e testar (Linux)

Go na versão de `nativo/go.mod`, `gcc` (o acesso ao PKCS#11 é por cgo), e, para os testes que fazem
o papel do cartão, o SoftHSM2 (`softhsm2` no Debian e no Ubuntu).

```sh
cd nativo
go vet ./... && go vet -tags dev ./...
go test ./...                 # os testes com SoftHSM2 pulam sem ele; ASSINADOR_SOFTHSM=<caminho do .so> aponta um
go test -tags dev ./...
go build -o ../bin/assinador ./cmd/assinador            # release: só chaves de produção
go build -tags dev -o ../bin/assinador-dev ./cmd/assinador  # desenvolvimento: aceita chave dev e localhost
```

`go generate ./internal/bilhete` regenera `internal/bilhete/chaves.go` a partir de
`protocolo/chaves-publicas.json`; um teste reprova se os dois divergirem. O desenho das estruturas
do PC/SC se confere contra os cabeçalhos do pcsc-lite (`libpcsclite-dev`):
`CGO_CFLAGS="$(pkg-config --cflags libpcsclite)" go test -tags pcsc_cabecalho ./internal/pcsc/`.

## Diagnóstico

```sh
bin/assinador diagnostico          # em frases, para o suporte (sem CPF)
bin/assinador diagnostico --json   # o mesmo relatório, em JSON
```

Mostra o sistema, as leitoras e o ATR de cada cartão (com o programa do fabricante que o lê,
quando o ATR está no catálogo medido), os programas de cartão (módulos PKCS#11) com o estado de
cada um, os certificados com os dígitos de CPF e CNPJ trocados por `*` (o nome do titular sai
inteiro), e avisos em frase ("o serviço pcscd não está
rodando", "este cartão usa o SafeSign, que não está instalado").

## Pacotes para Linux

```sh
instaladores/linux/empacotar.sh 1.0.0~dev.1 dist   # o .deb desta arquitetura e, no amd64, o .rpm
instaladores/linux/testar-pacotes.sh dist          # instala, roda e remove em contêiner (Docker)
```

São pacotes de DESENVOLVIMENTO: o programa com a tag `dev` e os manifestos com o ID provisório da
extensão. Os de produção (`empacotar.sh <X.Y.Z> dist producao`) só saem pela release, e só depois de
os IDs das lojas existirem: antes disso, o gerador de manifestos recusa.

## Repositório APT e DNF

Em produção, o Linux instala e atualiza pelo repositório `https://pacotes.ushield.app` (F7d do plano),
assinado pela mesma chave das releases. O pacote de produção se inscreve nele (o `.sources` do apt com
`Signed-By` próprio, o `.repo` do dnf com `gpgcheck` e `repo_gpgcheck`); o de desenvolvimento não.

```sh
# Ubuntu e Debian
curl -fsSL https://pacotes.ushield.app/assinador-ushield.gpg | sudo tee /usr/share/keyrings/assinador-ushield.gpg > /dev/null
curl -fsSL https://pacotes.ushield.app/assinador-ushield.sources | sudo tee /etc/apt/sources.list.d/assinador-ushield.sources > /dev/null
sudo apt update && sudo apt install confidata-assinador

# Fedora e Red Hat (o dnf mostra a impressão da chave na primeira vez: confira)
sudo curl -fsSL -o /etc/yum.repos.d/assinador-ushield.repo https://pacotes.ushield.app/assinador-ushield.repo
sudo dnf install confidata-assinador
```

O site se remonta a cada release publicada, pelo workflow `repositorio`, das três últimas releases,
conferidas como quem baixa confere (`instaladores/linux/repositorio/`):

```sh
instaladores/linux/repositorio/baixar-releases.sh entrada 3          # baixa e confere (gh)
instaladores/linux/repositorio/montar-apt.sh entrada/debs site       # pool, Packages, Release
instaladores/linux/repositorio/montar-dnf.sh entrada/rpms site       # só .rpm assinado (createrepo_c)
instaladores/linux/repositorio/herdar-do-site-no-ar.sh site           # índices que o cache ainda cita
instaladores/linux/repositorio/assinar-indices.sh site               # InRelease, Release.gpg, repomd.xml.asc
instaladores/linux/repositorio/testar-repositorio.sh site 1.1.0 [anterior.deb]   # Ubuntu, Debian, Fedora, Rocky
```

O `.rpm` é assinado por dentro no job `publicar` do release (`assinar-rpm.sh`), antes das somas. Os
scripts que assinam passam pela mesma guarda das somas (`instaladores/chave-das-releases.sh`). A
subchave das releases vence em 2028-12-13: o `nativo.yml` reprova a 90 dias do vencimento
(`instaladores/validade-da-chave.sh`), e a renovação está no cabeçalho desse script.

## Release

Uma tag `vX.Y.Z` (sem zero à esquerda) num commit que foi ponta da `main` roda o
`.github/workflows/release.yml`. Antes de montar, ele confere que o programa leva chave de bilhete de
produção e que a extensão (`extensao/package.json`) está na versão da tag, e roda de novo os testes do
programa (x64 e arm64) e da extensão, sem cache. Monta os pacotes Linux de produção (x64 e arm64,
instalados e removidos em contêiner: cada manifesto é o do gerador de produção, sem o ID de
desenvolvimento, e o programa e o pacote estão na versão da tag), os zips das extensões para as lojas
(reproduzíveis, com o `SOURCE_DATE_EPOCH` nas notas da release), o `SHA256SUMS` e o `SHA256SUMS.asc`.
A release nasce como RASCUNHO, com exatamente os cinco arquivos nomeados abaixo mais as somas, e quem
a publica é o Cairo, depois de conferir. Se já existe release ou rascunho da tag (um rascunho parcial
de uma execução que falhou, por exemplo), o workflow para: apague o rascunho e rode de novo. Os nomes
são estáveis, para o endereço `https://github.com/Gottbrok/assinador/releases/latest/download/<arquivo>`
não mudar entre versões: `assinador-linux-amd64.deb`, `assinador-linux-arm64.deb`,
`assinador-linux-x86_64.rpm` (o nome da arquitetura é o de cada gerenciador de pacotes),
`assinador-extensao-chrome.zip` e `assinador-extensao-firefox.zip` (os que vão às lojas; a pessoa
instala a extensão pela loja).

A assinatura das somas é conferida, antes de a release existir, com SÓ a chave pública de
`protocolo/chave-gpg-das-releases.asc`, e tem de ser da chave cuja impressão digital está pinada em
`protocolo/chave-gpg-das-releases.impressao` (uma linha, em hexadecimal maiúsculo, como o gpg a
imprime; é a que a tela de instalação mostra).

A guarda da chave: a PRIMÁRIA (só certifica) é gerada e fica fora de qualquer máquina ligada ao
GitHub, com o certificado de revogação guardado à parte. O segredo `ASSINADOR_GPG_CHAVE` leva só a
SUBCHAVE de assinatura (`gpg --armor --export-secret-subkeys <impressão>`), cifrada com a senha que vai
em `ASSINADOR_GPG_SENHA`; os dois moram SÓ no ambiente `release` do GitHub, e não entre os segredos do
repositório, que qualquer workflow de qualquer ramo lê. O script das somas recusa, antes de assinar, a
pública com mais de uma chave, com parte privada ou fora do pino, e o segredo sem a senha, com a
primária inteira, com mais de uma subchave de assinatura ou de outra chave. Subchave vazada ou vencida:
revogá-la com a primária, criar outra, e publicar a chave pública nova no repositório; a impressão
digital (a da primária) não muda.

Configuração do GitHub, feita pelo Cairo antes da primeira release: o ambiente `release` com os dois
segredos, o Cairo como revisor obrigatório e a política de implantação só para tags `v*.*.*`, e uma
regra de tag que só deixa o Cairo criar `v*`. O job que assina espera a aprovação dele antes de ler a
chave; sem a subchave ou sem a senha, o workflow para.

Quem baixa confere a impressão digital com a da tela de instalação e confere as somas com um chaveiro
só para isso, sem importar a chave no próprio:

```sh
gpg --show-keys chave-gpg-das-releases.asc          # a impressão digital é a da tela de instalação?
gpg --dearmor < chave-gpg-das-releases.asc > releases.gpg
gpgv --keyring ./releases.gpg SHA256SUMS.asc SHA256SUMS
sha256sum --check --ignore-missing SHA256SUMS
```

O MSI do Windows entra na release com a assinatura de código (F6b-ii): hoje existe só o MSI de
desenvolvimento, sem assinatura, descrito na seção do Windows.

## Windows (desenvolvimento)

No Windows o programa lê o repositório de certificados do usuário e assina pelo CNG ou pelo CSP do
fabricante, sem PKCS#11 e sem cgo: ele compila cruzado de qualquer sistema. O PIN é pedido pelo
diálogo do próprio Windows.

```sh
cd nativo
GOOS=windows GOARCH=amd64 go build -tags dev -o ../bin/assinador-dev.exe ./cmd/assinador
GOOS=windows GOARCH=amd64 go build -tags dev -o ../bin/manifestos-dev.exe ./cmd/manifestos
```

O CI publica os dois, com o `registrar-windows.ps1`, no artefato `assinador-dev-windows-amd64` (e
`-arm64`). No Windows, sem administrador. O que veio da internet é marcado e o PowerShell, por padrão,
não roda script: primeiro se desbloqueiam os arquivos, e o script roda com a política liberada só
para aquela execução:

```powershell
Unblock-File .\assinador-dev.exe, .\manifestos-dev.exe, .\registrar-windows.ps1
powershell -ExecutionPolicy Bypass -File .\registrar-windows.ps1 -Programa .\assinador-dev.exe -Manifestos .\manifestos-dev.exe
& "$env:LOCALAPPDATA\ConfidataAssinadorDev\assinador.exe" diagnostico
powershell -ExecutionPolicy Bypass -File .\registrar-windows.ps1 -Remover
```

O registro copia o programa para `%LOCALAPPDATA%\ConfidataAssinadorDev` (e tira da cópia a marca de
"veio da internet"), gera os manifestos (os IDs de extensão que o programa aceita) e grava as chaves
`HKCU` do Chrome, do Edge, do Chromium e do Firefox; `-Remover` desfaz tudo. O programa de
desenvolvimento não é assinado (a assinatura de código espera o certificado), e o SmartScreen pode pedir
confirmação na primeira execução. A chave dev do bilhete fica em
`%APPDATA%\confidata-assinador\chaves-dev.json`.

### O MSI de desenvolvimento

O CI publica também, no mesmo artefato, dois MSI de DESENVOLVIMENTO por arquitetura (o programa com
a tag `dev` e os manifestos com o ID provisório da extensão), nenhum assinado até o certificado de
assinatura de código:

| MSI | Instala em | Chaves | Para quem |
|---|---|---|---|
| `assinador-dev-windows-<arq>-usuario.msi` | `%LOCALAPPDATA%\Programs\Assinador uShield` | `HKCU` | a pessoa, sem administrador (dois cliques ou `msiexec /i`) |
| `assinador-dev-windows-<arq>-maquina.msi` | `%ProgramFiles%\Assinador uShield` | `HKLM` | o administrador, por GPO ou Intune |

Os dois levam o programa e os dois manifestos na mesma pasta, e as chaves do Chrome, do Edge, do
Chromium e do Firefox apontam para os manifestos; os manifestos apontam o programa pelo NOME, que os
navegadores resolvem a partir da pasta do manifesto.

O MSI por usuário se instala com dois cliques; sem assinatura, o SmartScreen pode pedir confirmação
("Mais informações", "Executar assim mesmo"), e o `Unblock-File` no arquivo baixado a evita. O por
máquina se instala em silêncio num prompt de ADMINISTRADOR (fora dele, o `/qn` falha sem perguntar
nada):

```powershell
msiexec /i assinador-dev-windows-amd64-maquina.msi /qn
```

A versão nova se instala por cima da instalada (o mesmo escopo; a mesma versão também, o que troca o
x64 emulado pelo arm64). Para remover, "Configurações, Aplicativos, Assinador uShield
(desenvolvimento)", ou `msiexec /x <arquivo> /qn` com o MESMO arquivo que instalou: cada MSI montado
é um produto novo, e o de outra execução do CI responde 1605.

Três cuidados:
- **Um mecanismo de cada vez.** O MSI por usuário e o `registrar-windows.ps1` gravam as mesmas chaves
  `HKCU`: rode `registrar-windows.ps1 -Remover` antes do MSI. E o Chrome e o Edge leem `HKCU` antes de
  `HKLM`, então, com o por usuário e o por máquina instalados, o navegador abre o por usuário (um MSI
  por máquina não remove o por usuário). Onde a política `NativeMessagingUserLevelHosts` do Chrome
  estiver desligada (organização gerenciada), só o MSI por máquina funciona.
- **Duas versões.** O PACOTE de desenvolvimento tem a versão `0.1.<execução do CI>`, abaixo de
  qualquer publicação; o PROGRAMA informa a da próxima publicação (hoje `1.0.0`), que é a que a
  biblioteca compara com a versão mínima, como os pacotes do Linux (`1.0.0~dev.N`). Um MSI de
  execução mais antiga não se instala por cima de um mais novo ("Uma versão mais nova do Assinador
  já está instalada"): remova antes.
- **A chave dev do bilhete** continua em `%APPDATA%\confidata-assinador\chaves-dev.json`, de cada
  pessoa que for assinar, também no MSI por máquina.

Montar, validar e provar os MSI é no Windows (o WiX monta MSI só lá), no PowerShell 7 (`pwsh`), com o
Go do `nativo/go.mod` e o WiX 5.0.2 sobre o .NET 8 (`dotnet tool install --global wix --version
5.0.2`; o 6 exige o EULA da taxa de manutenção da OSMF):

```powershell
.\instaladores\windows\empacotar.ps1 -VersaoDoMsi 0.1.1 -VersaoDoPrograma 1.0.0 -Saida dist -Arquitetura amd64
.\instaladores\windows\testar-instalador.ps1 -Msi dist\assinador-dev-windows-amd64-usuario.msi -Escopo usuario -VersaoDoPrograma 1.0.0
```

O `empacotar.ps1` roda os ICE (`wix msi validate`, que o `wix build` do WiX 5 não roda). O
`testar-instalador.ps1` confere a estrutura do pacote (no por usuário: nada exige elevação, todo
valor em `HKCU`, nenhuma pasta de máquina), parte de uma máquina sem o Assinador, instala (com
`-MsiAnterior` e `-VersaoAnteriorDoPrograma`, primeiro a versão anterior, para provar a
atualização), confere o produto, as chaves, os manifestos e o programa, conversa com ele como o
Chrome conversa, desinstala e reprova se sobrar arquivo, pasta ou chave. O CI roda os dois escopos
nas duas arquiteturas; o executor é administrador, então instalar numa conta comum e abrir pelo
navegador de verdade são do teste manual. O MSI de produção, com os IDs das lojas e assinado, é da
publicação, e atualiza o de desenvolvimento do mesmo escopo.

Os testes do Windows rodam no CI (job `windows`, em x64 e arm64): certificados com chave de
SOFTWARE criados pelo `New-SelfSignedCertificate` fazem o papel do cartão, um no caminho CNG e
outro no CSP. Fora do Windows, `GOOS=windows go vet ./...` e o `staticcheck` com `GOOS=windows`
(compilado para a máquina, e não por `go run`, que o compilaria para o Windows) pegam o que não
compila.

## Testar com o cartão, sem navegador

```sh
(cd nativo && go build -tags dev -o ../bin/assinador-dev ./cmd/assinador)
(cd ferramentas && go build -o ../bin/host-teste ./host-teste)
bin/host-teste gerar-chave        # par ES256 de desenvolvimento, fora do repositório
bin/host-teste listar             # a ref de cada certificado
bin/host-teste assinar --ref <ref> --saida assinatura.bin --certificado certificado.pem
```

O `assinar` mostra o que a janela de confirmação mostraria, pede o PIN no terminal (quando o
cartão o exige), confere a assinatura com o certificado e imprime o comando do `openssl` para
conferir de novo. O middleware do cartão que não estiver no catálogo medido entra, um caminho por
linha, em `~/.config/confidata-assinador/modulos`.
