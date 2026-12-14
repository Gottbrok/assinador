#!/usr/bin/env bash
# Baixa e confere os pacotes Linux das últimas releases PUBLICADAS (F7d do plano; decisão 2: o
# repositório se remonta a cada publicação a partir delas, sem estado guardado).
#
#   GH_TOKEN=... instaladores/linux/repositorio/baixar-releases.sh <pasta de saída> [QUANTAS]
#
# Rascunho e pré-release nunca entram. Cada release é conferida como quem baixa confere: o
# `SHA256SUMS.asc` com SÓ a chave pública do repositório (uma assinatura válida, de uma subchave da
# impressão pinada) e cada pacote pela soma. Escreve `<saída>/debs/` e `<saída>/rpms/` (nomes com a
# versão, para não colidirem), `<saída>/versao` (a mais nova, sem o `v`) e, havendo uma anterior,
# `<saída>/anterior.deb` (o amd64 dela, para o teste de atualização).
set -euo pipefail

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
  echo "uso: $0 <pasta de saída> [quantas releases]" >&2
  exit 2
fi
SAIDA="$(mkdir -p "$1" && cd "$1" && pwd)"
QUANTAS="${2:-3}"
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
PUBLICA="$RAIZ/protocolo/chave-gpg-das-releases.asc"
IMPRESSAO="$(cat "$RAIZ/protocolo/chave-gpg-das-releases.impressao")"
REPOSITORIO="${GITHUB_REPOSITORY:-Gottbrok/assinador}"

falhar() {
  echo "$1" >&2
  exit 1
}

CONFERIR="$(mktemp -d)"
trap 'gpgconf --homedir "$CONFERIR" --kill gpg-agent 2>/dev/null || true; rm -rf "$CONFERIR"' EXIT
chmod 700 "$CONFERIR"
gpg --homedir "$CONFERIR" --batch --quiet --import "$PUBLICA"

rm -rf "$SAIDA/debs" "$SAIDA/rpms" "$SAIDA/baixadas" "$SAIDA/versao" "$SAIDA/anterior.deb"
mkdir -p "$SAIDA/debs" "$SAIDA/rpms" "$SAIDA/baixadas"
mapfile -t TAGS < <(gh release list --repo "$REPOSITORIO" --exclude-drafts --exclude-pre-releases --limit "$QUANTAS" --json tagName --jq '.[].tagName')
[ "${#TAGS[@]}" -gt 0 ] || falhar "nenhuma release publicada em $REPOSITORIO"

for tag in "${TAGS[@]}"; do
  [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || falhar "a tag $tag não é vX.Y.Z"
  versao="${tag#v}"
  pasta="$SAIDA/baixadas/$tag"
  mkdir -p "$pasta"
  gh release download "$tag" --repo "$REPOSITORIO" --dir "$pasta" --pattern 'assinador-linux-*' --pattern 'SHA256SUMS' --pattern 'SHA256SUMS.asc'
  estado="$CONFERIR/estado-$tag"
  gpg --homedir "$CONFERIR" --batch --status-file "$estado" --verify "$pasta/SHA256SUMS.asc" "$pasta/SHA256SUMS" \
    || falhar "o SHA256SUMS.asc de $tag não confere com a chave pública do repositório"
  validas="$(grep '^\[GNUPG:\] VALIDSIG ' "$estado" || true)"
  [ "$(grep -c . <<< "$validas" || true)" = 1 ] || falhar "o SHA256SUMS.asc de $tag não tem exatamente uma assinatura válida"
  [ "$(awk '{ print $NF }' <<< "$validas")" = "$IMPRESSAO" ] || falhar "o SHA256SUMS de $tag não é assinado pela chave pinada ($IMPRESSAO)"
  (cd "$pasta" && sha256sum --check --quiet --ignore-missing SHA256SUMS) || falhar "uma soma de $tag não confere"
  for deb in "$pasta"/assinador-linux-*.deb; do
    [ -e "$deb" ] || continue
    cp "$deb" "$SAIDA/debs/${versao}-$(basename "$deb")"
  done
  for rpm in "$pasta"/assinador-linux-*.rpm; do
    [ -e "$rpm" ] || continue
    cp "$rpm" "$SAIDA/rpms/${versao}-$(basename "$rpm")"
  done
  echo "$tag conferida"
done

echo "${TAGS[0]#v}" > "$SAIDA/versao"
if [ "${#TAGS[@]}" -gt 1 ] && [ -f "$SAIDA/baixadas/${TAGS[1]}/assinador-linux-amd64.deb" ]; then
  cp "$SAIDA/baixadas/${TAGS[1]}/assinador-linux-amd64.deb" "$SAIDA/anterior.deb"
fi
echo "releases: ${TAGS[*]}"
