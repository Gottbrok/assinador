#!/usr/bin/env bash
# Assina os índices do repositório APT e DNF com a subchave das releases e põe ao lado o que a pessoa
# precisa para se inscrever (F7d do plano).
#
#   ASSINADOR_GPG_CHAVE=<subchave, armada> ASSINADOR_GPG_SENHA=<senha> \
#     instaladores/linux/repositorio/assinar-indices.sh <pasta do site>
#
# Passa pela mesma guarda das somas (`instaladores/chave-das-releases.sh`). No APT: o `InRelease`
# (o Release em texto assinado) e o `Release.gpg` (destacado), os dois em SHA-512. No DNF, se houver: o
# `repomd.xml.asc`. Na raiz do site: `chave.asc` (a pública do repositório, a mesma de
# `protocolo/`), `assinador-ushield.gpg` (a mesma em binário, para o `Signed-By`), o
# `assinador-ushield.sources` e o `assinador-ushield.repo` que o pacote instala, e um `index.html`.
# Cada assinatura é conferida, antes de sair, com SÓ a chave pública do repositório, e tem de ser de
# uma subchave da chave pinada.
set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo "uso: $0 <pasta do site>" >&2
  exit 2
fi
SITE="$(cd "$1" && pwd)"
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
# shellcheck source=../../chave-das-releases.sh
source "$RAIZ/instaladores/chave-das-releases.sh"

[ -s "$SITE/apt/dists/stable/Release" ] || falhar "falta o apt/dists/stable/Release (rode o montar-apt.sh antes)"

assinar() {
  # $1: modo do gpg (--clearsign ou --detach-sign), $2: saída, $3: entrada
  printf '%s' "$ASSINADOR_GPG_SENHA" | gpg --homedir "$ASSINAR" --batch --quiet --yes --pinentry-mode loopback \
    --passphrase-fd 0 --local-user "$IMPRESSAO" --digest-algo SHA512 --armor "$1" --output "$2" "$3"
}

conferir() {
  # $@: argumentos do gpg --verify. A assinatura tem de ser uma só, válida, de uma subchave da pinada.
  local estado="$CONFERIR/estado"
  if ! gpg --homedir "$CONFERIR" --batch --status-file "$estado" --verify "$@"; then
    falhar "a assinatura de $1 não confere com a chave pública do repositório (a saída do gpg está acima)"
  fi
  local validas
  validas="$(grep '^\[GNUPG:\] VALIDSIG ' "$estado" || true)"
  [ "$(grep -c . <<< "$validas" || true)" = 1 ] || falhar "$1 não tem exatamente uma assinatura válida"
  [ "$(awk '{ print $NF }' <<< "$validas")" = "$IMPRESSAO" ] || falhar "a assinatura de $1 não é da chave pinada ($IMPRESSAO)"
}

RELEASE="$SITE/apt/dists/stable"
rm -f "$RELEASE/InRelease" "$RELEASE/Release.gpg"
assinar --clearsign "$RELEASE/InRelease" "$RELEASE/Release"
assinar --detach-sign "$RELEASE/Release.gpg" "$RELEASE/Release"
conferir "$RELEASE/InRelease"
conferir "$RELEASE/Release.gpg" "$RELEASE/Release"

REPOMD="$SITE/dnf/x86_64/repodata/repomd.xml"
if [ -s "$REPOMD" ]; then
  rm -f "$REPOMD.asc"
  assinar --detach-sign "$REPOMD.asc" "$REPOMD"
  conferir "$REPOMD.asc" "$REPOMD"
fi

cp "$PUBLICA" "$SITE/chave.asc"
gpg --batch --dearmor < "$PUBLICA" > "$SITE/assinador-ushield.gpg"
cp "$RAIZ/instaladores/linux/repositorio/assinador-ushield.sources" "$RAIZ/instaladores/linux/repositorio/assinador-ushield.repo" "$SITE/"
cp "$RAIZ/instaladores/linux/repositorio/index.html" "$SITE/index.html"
chmod 644 "$SITE"/chave.asc "$SITE"/assinador-ushield.* "$SITE/index.html" "$RELEASE"/InRelease "$RELEASE"/Release.gpg
echo "índices assinados e conferidos contra a chave $IMPRESSAO"
