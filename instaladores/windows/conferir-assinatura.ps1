<#
Confere a assinatura Authenticode de arquivos do Assinador no Windows (F6b-ii), como o Windows confere
quem os baixa: para cada arquivo, a assinatura é VÁLIDA (cadeia até uma raiz confiável do sistema, sem
revogação), tem CARIMBO DO TEMPO (a assinatura continua válida depois que o certificado vence) e o editor
é a organização esperada (`O=` do certificado do signatário, a razão social que a janela do UAC e o
SmartScreen mostram). E o `signtool verify /pa`, a política de autenticode padrão, aceita o arquivo.

  .\instaladores\windows\conferir-assinatura.ps1 -Editor 'KNOW FOREVER TECNOLOGIA LTDA' -Arquivo dist\assinador.exe, dist\x.msi

Roda no PowerShell 7 (`pwsh`), num executor Windows com o Windows SDK (o `signtool.exe`).
#>
#Requires -Version 7.2
param(
  [Parameter(Mandatory)][string]$Editor,
  [Parameter(Mandatory)][string[]]$Arquivo
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# O signtool do SDK mais novo, na arquitetura da máquina (ou o x64, que o arm64 emula).
$pastasDoSdk = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'
$arquitetura = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'x64' }
$signtool = Get-ChildItem -LiteralPath $pastasDoSdk -Directory -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -match '^10\.' } | Sort-Object { [version]$_.Name } -Descending |
  ForEach-Object { foreach ($a in $arquitetura, 'x64') { Join-Path $_.FullName "$a\signtool.exe" } } |
  Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $signtool) { throw "Não achei o signtool.exe do Windows SDK em $pastasDoSdk." }

# O `O=` do nome do signatário, lido pelo .NET (o valor pode vir entre aspas, se tiver vírgula).
function Organizacao-DoSignatario([System.Security.Cryptography.X509Certificates.X509Certificate2]$certificado) {
  $nome = $certificado.SubjectName.Format($true)
  foreach ($linha in $nome -split "`r?`n") {
    if ($linha -match '^\s*O=(.*)$') { return $Matches[1].Trim().Trim('"') }
  }
  $null
}

foreach ($caminho in $Arquivo) {
  $caminho = (Resolve-Path -LiteralPath $caminho).Path
  $assinatura = Get-AuthenticodeSignature -LiteralPath $caminho
  if ($assinatura.Status -ne 'Valid') { throw "A assinatura de $caminho não é válida: $($assinatura.Status) ($($assinatura.StatusMessage))." }
  if ($null -eq $assinatura.TimeStamperCertificate) { throw "A assinatura de $caminho não tem carimbo do tempo." }
  $organizacao = Organizacao-DoSignatario $assinatura.SignerCertificate
  if ($organizacao -cne $Editor) { throw "O editor de $caminho é '$organizacao', e não '$Editor'." }
  & $signtool verify /pa /tw $caminho
  if ($LASTEXITCODE -ne 0) { throw "O signtool verify /pa recusou $caminho (saiu com $LASTEXITCODE)." }
  Write-Output "assinado: $caminho, por $organizacao, carimbo de $($assinatura.TimeStamperCertificate.Subject)"
}
