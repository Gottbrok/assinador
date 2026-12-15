<#
Monta e valida os MSI do Assinador para o Windows (F6b): o por usuário (sem administrador) e o por
máquina (GPO e Intune), da arquitetura pedida. Os manifestos saem de `nativo/cmd/manifestos -relativo`,
com as mesmas extensões que o programa aceita (regra 13 do CLAUDE.md). É o par dos `.deb` e `.rpm` de
`instaladores/linux` (regra 14).

Dois modos, como o `empacotar.sh` do Linux:
- `-Modo desenvolvimento` (o padrão, o do `nativo.yml`): o programa com a tag `dev`, compilado aqui, os IDs
  de desenvolvimento e os nomes `assinador-dev-windows-<arquitetura>-<escopo>.msi`. Sem assinatura.
- `-Modo producao` (só o `release.yml`, F6b-ii): o programa SEM a tag `dev`, os IDs das lojas e os nomes
  estáveis `assinador-windows-<arquitetura>-<escopo>.msi`. O programa NÃO é compilado aqui: vem pronto e
  JÁ ASSINADO em `-Programa` (a pasta com o `assinador.exe` da arquitetura), porque o job que assina não
  roda ferramenta de build. A assinatura do MSI é do passo seguinte do `release.yml`.

Roda no Windows, no PowerShell 7 (`pwsh`), com o Go do `nativo/go.mod` e o WiX 5.0.2 (`dotnet tool
install --global wix --version 5.0.2`; o 6 exige o EULA da taxa de manutenção da OSMF):

  .\instaladores\windows\empacotar.ps1 -VersaoDoMsi 0.1.1 -VersaoDoPrograma 1.0.0 -Saida dist -Arquitetura amd64
  .\instaladores\windows\empacotar.ps1 -Modo producao -Programa assinado\amd64 -VersaoDoMsi 1.1.0 -VersaoDoPrograma 1.1.0 -Saida dist -Arquitetura amd64

São DUAS versões, como no Linux (`1.0.0~dev.1` é o pacote, e o programa informa `1.0.0`):
- `-VersaoDoMsi` é a do pacote, a que o Windows Installer compara para atualizar: `X.Y.Z` até
  `255.255.65535`, e no desenvolvimento abaixo da primeira publicação (o MSI de produção atualiza o de
  desenvolvimento);
- `-VersaoDoPrograma` é a que o programa informa (`main.versao`), a da PRÓXIMA publicação, que a
  biblioteca compara com a versão mínima (`protocolo/PROTOCOLO.md`). Em produção as duas são a da tag, e o
  script confere que o `-Programa` informa exatamente ela.

Escreve os dois MSI na pasta de saída e os valida pelos ICE (`wix msi validate`), que o `wix build` do WiX 5
não roda. No PowerShell 7: o 5.1 lê o script sem BOM como ANSI.
#>
#Requires -Version 7.2
param(
  [ValidateSet('desenvolvimento', 'producao')][string]$Modo = 'desenvolvimento',
  [string]$Programa,
  [Parameter(Mandatory)][string]$VersaoDoMsi,
  [Parameter(Mandatory)][string]$VersaoDoPrograma,
  [Parameter(Mandatory)][string]$Saida,
  [Parameter(Mandatory)][ValidateSet('amd64', 'arm64')][string]$Arquitetura
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# X.Y.Z sem zero à esquerda (a biblioteca compara número a número, e o Windows Installer também).
$FormaDaVersao = '^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$'
if ($VersaoDoMsi -notmatch $FormaDaVersao -or [long]$Matches[1] -gt 255 -or [long]$Matches[2] -gt 255 -or [long]$Matches[3] -gt 65535) {
  throw "A versão do MSI $VersaoDoMsi não é X.Y.Z nos limites do Windows Installer (até 255.255.65535, sem zero à esquerda)."
}
if ($VersaoDoPrograma -notmatch $FormaDaVersao) {
  throw "A versão do programa $VersaoDoPrograma não é X.Y.Z (sem zero à esquerda)."
}
if ($Modo -eq 'producao') {
  if (-not $Programa) { throw 'Em produção, informe -Programa: a pasta com o assinador.exe já assinado.' }
  if ($VersaoDoMsi -ne $VersaoDoPrograma) { throw "Em produção, o MSI e o programa têm a versão da tag ($VersaoDoMsi e $VersaoDoPrograma)." }
  $ProgramaPronto = Join-Path (Resolve-Path -LiteralPath $Programa).Path 'assinador.exe'
  if (-not (Test-Path -LiteralPath $ProgramaPronto -PathType Leaf)) { throw "Não há assinador.exe em $Programa." }
  # Sem argumento de tag nenhum: texto vazio num comando nativo some no PowerShell 7.2 e deslocaria o
  # argumento seguinte para o lugar da tag.
  $ArgumentosDeTag = @()
  $Prefixo = 'assinador'
} else {
  if ($Programa) { throw 'O -Programa é só de produção: no desenvolvimento o programa é compilado aqui.' }
  $ArgumentosDeTag = @('-tags', 'dev')
  $Prefixo = 'assinador-dev'
}

$Raiz = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
New-Item -ItemType Directory -Force -Path $Saida | Out-Null
$SaidaAbsoluta = (Resolve-Path -LiteralPath $Saida).Path
$Trabalho = Join-Path ([System.IO.Path]::GetTempPath()) ('assinador-msi-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $Trabalho | Out-Null

# As variáveis do Go que o script troca, com o valor que a sessão de quem o chamou tinha: voltam no fim.
$AmbienteAnterior = @{}
foreach ($nome in 'GOOS', 'GOARCH', 'CGO_ENABLED') { $AmbienteAnterior[$nome] = [Environment]::GetEnvironmentVariable($nome) }
# Valor `$null` apaga a variável (o `[Environment]::SetEnvironmentVariable` receberia texto vazio: o
# PowerShell converte `$null` em "" nos parâmetros `string` do .NET).
function Definir-Ambiente([hashtable]$valores) {
  foreach ($nome in $valores.Keys) {
    if ($null -eq $valores[$nome]) { Remove-Item -LiteralPath "Env:$nome" -ErrorAction SilentlyContinue }
    else { Set-Item -LiteralPath "Env:$nome" -Value $valores[$nome] }
  }
}

try {
  Push-Location -LiteralPath (Join-Path $Raiz 'nativo')
  try {
    if ($Modo -eq 'producao') {
      # O programa pronto, assinado: copiado sem tocar nele (qualquer byte a mais quebraria a assinatura).
      Copy-Item -LiteralPath $ProgramaPronto -Destination (Join-Path $Trabalho 'assinador.exe')
    } else {
      # O programa, compilado para a arquitetura do pacote (sem cgo: o provedor do Windows é por syscall).
      Definir-Ambiente @{ GOOS = 'windows'; GOARCH = $Arquitetura; CGO_ENABLED = '0' }
      & go build -trimpath @ArgumentosDeTag -ldflags "-X main.versao=$VersaoDoPrograma" -o (Join-Path $Trabalho 'assinador.exe') ./cmd/assinador
      if ($LASTEXITCODE -ne 0) { throw "O go build saiu com $LASTEXITCODE." }
    }
    # O gerador roda na máquina que empacota, e escreve os manifestos apontando o programa pelo nome. Sem
    # a tag `dev`, ele escreve os IDs das lojas (e recusa se o build não tiver nenhum).
    Definir-Ambiente @{ GOOS = $null; GOARCH = $null; CGO_ENABLED = $null }
    & go run @ArgumentosDeTag ./cmd/manifestos -saida $Trabalho -programa assinador.exe -relativo
    if ($LASTEXITCODE -ne 0) { throw "O gerador de manifestos saiu com $LASTEXITCODE." }
  } finally {
    Pop-Location
    Definir-Ambiente $AmbienteAnterior
  }

  # Em produção, o programa pronto tem de informar a versão da tag: um .exe de outra versão daria à página
  # uma versão que não é a do pacote. Só na arquitetura da máquina (o arm64 roda o x64 emulado, o
  # contrário não).
  if ($Modo -eq 'producao' -and ($Arquitetura -eq 'amd64' -or $env:PROCESSOR_ARCHITECTURE -eq 'ARM64')) {
    $informada = (& (Join-Path $Trabalho 'assinador.exe') versao | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $informada -ne $VersaoDoPrograma) { throw "O programa em $Programa informa '$informada', e não $VersaoDoPrograma." }
  }

  $ArquiteturaDoWix = @{ amd64 = 'x64'; arm64 = 'arm64' }[$Arquitetura]
  $Fonte = Join-Path $Raiz 'instaladores\windows\Assinador.wxs'
  foreach ($escopo in 'usuario', 'maquina') {
    $msi = Join-Path $SaidaAbsoluta "$Prefixo-windows-$Arquitetura-$escopo.msi"
    & wix build -arch $ArquiteturaDoWix -d "Versao=$VersaoDoMsi" -d "Escopo=$escopo" -d "Modo=$Modo" -d "Origem=$Trabalho" -o $msi $Fonte
    if ($LASTEXITCODE -ne 0) { throw "O wix build ($escopo) saiu com $LASTEXITCODE." }
    # Os ICE, com o .wixpdb ao lado para a linha do fonte. No MSI por usuário o ICE91 avisa dos arquivos
    # no perfil, e a Microsoft o dá por inofensivo em pacote só por usuário: aviso não reprova.
    & wix msi validate -intermediateFolder (Join-Path $Trabalho "ice-$escopo") $msi
    if ($LASTEXITCODE -ne 0) { throw "O wix msi validate ($escopo) saiu com $LASTEXITCODE." }
  }
  # O .wixpdb (símbolos do instalador) não vai para o artefato.
  Get-ChildItem -LiteralPath $SaidaAbsoluta -Filter '*.wixpdb' | Remove-Item
} finally {
  Remove-Item -LiteralPath $Trabalho -Recurse -Force -ErrorAction SilentlyContinue
}
Get-ChildItem -LiteralPath $SaidaAbsoluta -Filter "$Prefixo-windows-*.msi" | Select-Object Name, Length | Format-Table -AutoSize
