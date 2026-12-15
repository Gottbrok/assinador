#!/usr/bin/env bash
# Assina arquivos do Windows (`.exe`, `.msi`) com o certificado de assinatura de código da Confidata
# (KNOW FOREVER TECNOLOGIA LTDA, SSL.com, chave no eSigner), por Authenticode e com carimbo do tempo
# (F6b-ii do plano). Roda nos jobs `windows-assinar-*` do release.yml, no Ubuntu, dentro do ambiente
# `release`, e não roda ferramenta de build: recebe os arquivos prontos e os devolve assinados no mesmo
# lugar.
#
#   ESIGNER_USUARIO=<conta> ESIGNER_SENHA=<senha> ESIGNER_CREDENCIAL=<id da credencial> \
#   ESIGNER_TOTP=<segredo do TOTP> instaladores/windows/assinar.sh <arquivo>...
#
# O CodeSignTool da SSL.com é baixado da release dele no GitHub, na versão PINADA abaixo, e só roda se o
# zip tiver a soma pinada: trocar de versão é trocar as duas linhas juntas, depois de baixar e conferir.
# A conferência que vale é a do Windows (`conferir-assinatura.ps1`, no job seguinte); aqui só se confere
# que cada arquivo SAIU com uma assinatura dentro (o `osslsigncode extract-signature`).
set -euo pipefail

VERSAO_DO_CODESIGNTOOL="v1.3.2"
SOMA_DO_CODESIGNTOOL="f14b1e1ef14bfa1fd00279c363aab0debbf5dcfba0e4bcdce5d22bb771de0e3a"

falhar() { echo "assinar: $*" >&2; exit 1; }
# O arquivo traz uma assinatura Authenticode (sem conferir a cadeia: isso é do Windows).
tem_assinatura() {
  local extraida
  extraida="$(mktemp)"
  osslsigncode extract-signature -in "$1" -out "$extraida" >/dev/null 2>&1 && [ -s "$extraida" ]
  local resultado=$?
  rm -f "$extraida"
  return "$resultado"
}

if [ "$#" -lt 1 ]; then
  echo "uso: $0 <arquivo>..." >&2
  exit 2
fi
for variavel in ESIGNER_USUARIO ESIGNER_SENHA ESIGNER_CREDENCIAL ESIGNER_TOTP; do
  [ -n "${!variavel:-}" ] || falhar "falta $variavel no ambiente (segredo do ambiente release)"
done
command -v java >/dev/null || falhar "falta o java (o CodeSignTool é um .jar)"
command -v osslsigncode >/dev/null || falhar "falta o osslsigncode (no Ubuntu, sudo apt-get install osslsigncode)"
for arquivo in "$@"; do
  case "$arquivo" in
    *.exe|*.msi) ;;
    *) falhar "$arquivo não é .exe nem .msi" ;;
  esac
  [ -f "$arquivo" ] || falhar "$arquivo não existe"
  if tem_assinatura "$arquivo"; then
    falhar "$arquivo já tem assinatura: assinar de novo empilharia outra"
  fi
done

TRABALHO="$(mktemp -d)"
trap 'rm -rf "$TRABALHO"' EXIT
curl -fsSL --retry 3 -o "$TRABALHO/codesigntool.zip" \
  "https://github.com/SSLcom/CodeSignTool/releases/download/$VERSAO_DO_CODESIGNTOOL/CodeSignTool-$VERSAO_DO_CODESIGNTOOL.zip"
echo "$SOMA_DO_CODESIGNTOOL  $TRABALHO/codesigntool.zip" | sha256sum -c --quiet - \
  || falhar "o zip do CodeSignTool $VERSAO_DO_CODESIGNTOOL não tem a soma pinada"
unzip -q "$TRABALHO/codesigntool.zip" -d "$TRABALHO/codesigntool"
JAR="$(find "$TRABALHO/codesigntool/jar" -maxdepth 1 -name 'code_sign_tool-*.jar' | head -1)"
[ -n "$JAR" ] || falhar "o zip do CodeSignTool não trouxe o .jar"

for arquivo in "$@"; do
  saida="$TRABALHO/assinado"
  rm -rf "$saida" && mkdir -p "$saida"
  # Da pasta do CodeSignTool: ele lê `conf/code_sign_tool.properties` (os endereços de produção da SSL.com)
  # e escreve os logs em `logs/`, relativos à pasta corrente, e os dois somem com o trabalho.
  (
    cd "$TRABALHO/codesigntool"
    java -jar "$JAR" sign \
      "-username=$ESIGNER_USUARIO" \
      "-password=$ESIGNER_SENHA" \
      "-credential_id=$ESIGNER_CREDENCIAL" \
      "-totp_secret=$ESIGNER_TOTP" \
      "-input_file_path=$(realpath "$arquivo")" \
      "-output_dir_path=$saida"
  ) > "$TRABALHO/saida.txt" 2>&1 || { cat "$TRABALHO/saida.txt" >&2; falhar "o CodeSignTool recusou $arquivo"; }
  assinado="$saida/$(basename "$arquivo")"
  # O código de saída sozinho não prova nada: o que prova é o arquivo assinado, com a assinatura dentro.
  if [ ! -f "$assinado" ] || ! tem_assinatura "$assinado"; then
    cat "$TRABALHO/saida.txt" >&2
    falhar "$arquivo não saiu assinado"
  fi
  mv -f "$assinado" "$arquivo"
  echo "assinado: $arquivo"
done
