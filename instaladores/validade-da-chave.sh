#!/usr/bin/env bash
# A vigia da validade da subchave de assinatura das releases (F7d do plano). O apt recusa índice
# assinado por chave vencida, e o repositório pararia de atualizar a máquina de todo mundo: este script
# reprova quando a subchave de assinatura de `protocolo/chave-gpg-das-releases.asc` vence em menos de
# DIAS dias (90 por padrão). Roda no nativo.yml (todo push) e antes de publicar o repositório.
#
#   instaladores/validade-da-chave.sh [DIAS]
#
# Renovar: com a primária guardada fora da máquina, `gpg --quick-set-expire <impressão> 2y <subchave>`,
# exportar a pública nova para `protocolo/chave-gpg-das-releases.asc` (a impressão não muda) e soltar uma
# versão do pacote, que leva o chaveiro novo, ANTES do vencimento.
set -euo pipefail
DIAS="${1:-90}"
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHAVEIRO="$(mktemp -d)"
trap 'rm -rf "$CHAVEIRO"' EXIT
listagem="$(gpg --homedir "$CHAVEIRO" --batch --with-colons --show-keys "$RAIZ/protocolo/chave-gpg-das-releases.asc")"
# A subchave de assinatura válida que vence por último (campo 7: vencimento em segundos; vazio é sem vencimento).
vence="$(awk -F: '$1 == "sub" && $12 ~ /s/ && $2 != "e" && $2 != "r" { if ($7 == "") { print "nunca"; exit } if ($7 > m) m = $7 } END { if (m) print m }' <<< "$listagem" | head -1)"
[ -n "$vence" ] || { echo "a chave das releases não tem subchave de assinatura válida" >&2; exit 1; }
if [ "$vence" = nunca ]; then
  echo "a subchave de assinatura das releases não vence"
  exit 0
fi
restam=$(( (vence - $(date +%s)) / 86400 ))
data="$(date -u -d "@$vence" +%Y-%m-%d)"
if [ "$restam" -lt "$DIAS" ]; then
  echo "a subchave de assinatura das releases vence em $data ($restam dias): renove a validade com a primária guardada fora da máquina (instruções no cabeçalho deste script)" >&2
  exit 1
fi
echo "a subchave de assinatura das releases vence em $data ($restam dias)"
