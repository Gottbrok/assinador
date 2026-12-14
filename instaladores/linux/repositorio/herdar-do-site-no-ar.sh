#!/usr/bin/env bash
# Herda do site no ar os arquivos IMUTÁVEIS que os índices ainda em cache citam (F7d do plano; achado da
# auditoria). O GitHub Pages serve com 10 minutos de cache: logo depois de uma publicação, uma máquina
# pode receber o InRelease ou o repomd.xml da publicação ANTERIOR, e eles citam índices pela soma. O
# site se remonta do zero a cada publicação, então sem esta herança esses índices sumiriam e a
# atualização falharia até o cache vencer.
#
#   instaladores/linux/repositorio/herdar-do-site-no-ar.sh <pasta do site> [endereço]
#
# Baixa o InRelease e o repomd.xml que estão no ar e, para cada índice que eles citam, a cópia
# `by-hash/SHA256/<soma>` do apt e o `repodata/<soma>-*` do dnf, conferindo a soma de cada arquivo
# antes de guardá-lo (um arquivo herdado só é usado por quem confere a soma pelo índice assinado que o
# citou, mas nada que não confere entra). Primeira publicação, site fora do ar ou arquivo que não
# baixa: segue sem herdar, com aviso; a herança nunca derruba a publicação.
set -euo pipefail

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
  echo "uso: $0 <pasta do site> [endereço]" >&2
  exit 2
fi
SITE="$(cd "$1" && pwd)"
BASE="${2:-https://pacotes.ushield.app}"
TRABALHO="$(mktemp -d)"
trap 'rm -rf "$TRABALHO"' EXIT
herdados=0

baixar() {
  curl -fsSL --max-time 30 "$1" -o "$2" 2>/dev/null
}

# APT: as linhas da seção SHA256 do InRelease no ar (" <soma> <tamanho> <caminho>").
if baixar "$BASE/apt/dists/stable/InRelease" "$TRABALHO/InRelease"; then
  while read -r soma _ caminho; do
    case "$caminho" in main/binary-*/Packages|main/binary-*/Packages.gz) ;; *) continue ;; esac
    [[ "$soma" =~ ^[0-9a-f]{64}$ ]] || continue
    destino="$SITE/apt/dists/stable/$(dirname "$caminho")/by-hash/SHA256/$soma"
    [ -e "$destino" ] && continue
    mkdir -p "$(dirname "$destino")"
    if baixar "$BASE/apt/dists/stable/$(dirname "$caminho")/by-hash/SHA256/$soma" "$TRABALHO/indice" \
      || baixar "$BASE/apt/dists/stable/$caminho" "$TRABALHO/indice"; then
      if [ "$(sha256sum < "$TRABALHO/indice" | cut -d' ' -f1)" = "$soma" ]; then
        cp "$TRABALHO/indice" "$destino"
        herdados=$((herdados + 1))
      else
        echo "aviso: $caminho no ar não tem a soma que o InRelease no ar cita; não herdado"
      fi
    fi
  done < <(awk '/^SHA256:/ { dentro = 1; next } /^[A-Za-z]/ { dentro = 0 } dentro && NF == 3 { print }' "$TRABALHO/InRelease")
else
  echo "aviso: sem InRelease no ar em $BASE (primeira publicação?): nada a herdar do apt"
fi

# DNF: os arquivos que o repomd.xml no ar cita (os nomes já levam a soma).
if [ -d "$SITE/dnf/x86_64/repodata" ] && baixar "$BASE/dnf/x86_64/repodata/repomd.xml" "$TRABALHO/repomd.xml"; then
  while read -r caminho; do
    nome="$(basename "$caminho")"
    [[ "$nome" =~ ^([0-9a-f]{64})-[a-z_]+\.(xml|sqlite)\.(gz|zst|bz2|xz)$ ]] || continue
    soma="${BASH_REMATCH[1]}"
    destino="$SITE/dnf/x86_64/repodata/$nome"
    [ -e "$destino" ] && continue
    if baixar "$BASE/dnf/x86_64/$caminho" "$TRABALHO/dado" \
      && [ "$(sha256sum < "$TRABALHO/dado" | cut -d' ' -f1)" = "$soma" ]; then
      cp "$TRABALHO/dado" "$destino"
      herdados=$((herdados + 1))
    fi
  done < <(grep -o 'href="repodata/[^"]*"' "$TRABALHO/repomd.xml" | sed 's/^href="//; s/"$//')
fi
echo "herdados do site no ar: $herdados arquivo(s)"
