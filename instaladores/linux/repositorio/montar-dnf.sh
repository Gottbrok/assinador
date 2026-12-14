#!/usr/bin/env bash
# O repositório DNF do Assinador (F7d do plano), SEM a assinatura do índice: quem assina o
# `repomd.xml` é o `assinar-indices.sh`.
#
#   instaladores/linux/repositorio/montar-dnf.sh <pasta com os .rpm> <pasta do site>
#
# Escreve `<site>/dnf/x86_64/` com os `.rpm` e o `repodata/` do `createrepo_c` (compressão gzip, que o
# dnf do Rocky 9 lê). Só entra `.rpm` ASSINADO por dentro: o `.repo` pede `gpgcheck=1`, e um pacote sem
# assinatura derrubaria a instalação de quem o recebesse (os da v1.0.0 não são assinados e ficam fora,
# com aviso). Sem nenhum assinado, não há repositório DNF, e o script diz isso sem falhar.
set -euo pipefail

if [ "$#" -ne 2 ]; then
  echo "uso: $0 <pasta com os .rpm> <pasta do site>" >&2
  exit 2
fi
ENTRADA="$(cd "$1" && pwd)"
SITE="$(mkdir -p "$2" && cd "$2" && pwd)"
DNF="$SITE/dnf"

rm -rf "$DNF"
achou=0
for rpm in "$ENTRADA"/*.rpm; do
  [ -e "$rpm" ] || continue
  nome="$(rpm -qp --qf '%{NAME}' "$rpm" 2>/dev/null)"
  arquitetura="$(rpm -qp --qf '%{ARCH}' "$rpm" 2>/dev/null)"
  versao="$(rpm -qp --qf '%{VERSION}' "$rpm" 2>/dev/null)"
  [ "$nome" = confidata-assinador ] || { echo "$(basename "$rpm") não é o confidata-assinador ($nome)" >&2; exit 1; }
  [ "$arquitetura" = x86_64 ] || { echo "$(basename "$rpm"): arquitetura $arquitetura fora do repositório" >&2; exit 1; }
  case "$versao" in *~*|*-*) echo "$(basename "$rpm") é de desenvolvimento ($versao)" >&2; exit 1 ;; esac
  assinatura="$(rpm -qp --qf '%{RSAHEADER:pgpsig}|%{DSAHEADER:pgpsig}' "$rpm" 2>/dev/null || true)"
  if ! grep -qi 'key id' <<< "$assinatura"; then
    echo "aviso: $(basename "$rpm") ($versao) não é assinado por dentro e fica fora do repositório DNF"
    continue
  fi
  mkdir -p "$DNF/x86_64"
  cp "$rpm" "$DNF/x86_64/confidata-assinador-$versao.x86_64.rpm"
  achou=$((achou + 1))
done
if [ "$achou" = 0 ]; then
  echo "nenhum .rpm assinado em $ENTRADA: sem repositório DNF nesta publicação"
  exit 0
fi
createrepo_c --general-compress-type=gz --checksum=sha256 "$DNF/x86_64" >/dev/null
echo "repositório DNF em $DNF: $achou pacote(s)"
