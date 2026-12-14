#!/usr/bin/env bash
# As somas da release e a assinatura delas (F7a, §3.10 do plano). Escreve o `SHA256SUMS` com cada
# arquivo da pasta, assina com a subchave GPG das releases (`SHA256SUMS.asc`, destacada e em texto) e
# confere as duas coisas como quem baixa confere: `sha256sum -c`, e `gpg --verify` com SÓ a chave
# pública do repositório (`protocolo/chave-gpg-das-releases.asc`), exigindo que quem assinou seja a
# chave da impressão digital PINADA em `protocolo/chave-gpg-das-releases.impressao`.
#
#   ASSINADOR_GPG_CHAVE=<subchave, armada> ASSINADOR_GPG_SENHA=<senha> instaladores/somas-e-assinatura.sh <pasta>
#
# Antes de assinar, confere a guarda da chave (regra 13 do CLAUDE.md): a pública do repositório é UMA
# chave primária, é a da impressão pinada, e não traz parte privada; o segredo traz a primária só como
# ESBOÇO (ela fica fora do CI, com o certificado de revogação) e exatamente uma subchave de assinatura,
# cifrada com a senha. Qualquer desvio para o script antes de assinar. Sem a pública, sem a impressão,
# sem a subchave ou sem a senha, nada é assinado: release sem somas assinadas não sai. O segredo nunca
# aparece na saída; a saída do gpg aparece, para a causa de uma recusa ficar à vista.
set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo "uso: $0 <pasta com os arquivos da release>" >&2
  exit 2
fi
PASTA="$(cd "$1" && pwd)"
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=chave-das-releases.sh
source "$RAIZ/instaladores/chave-das-releases.sh"

cd "$PASTA"
rm -f SHA256SUMS SHA256SUMS.asc
# Os nomes da release não têm espaço (§3.10: nomes estáveis); em ordem, para a lista ser a mesma em
# qualquer máquina.
mapfile -t ARQUIVOS < <(find . -maxdepth 1 -type f -printf '%f\n' | LC_ALL=C sort)
if [ "${#ARQUIVOS[@]}" -eq 0 ]; then
  falhar "nenhum arquivo em $PASTA"
fi
sha256sum -- "${ARQUIVOS[@]}" > SHA256SUMS

printf '%s' "$ASSINADOR_GPG_SENHA" | gpg --homedir "$ASSINAR" --batch --quiet --yes --pinentry-mode loopback --passphrase-fd 0 --local-user "$IMPRESSAO" --armor --detach-sign --output SHA256SUMS.asc SHA256SUMS

# A conferência de quem baixa, com a pública do repositório, e a assinatura tem de ser de UMA
# subchave da chave pinada (o último campo do VALIDSIG é a primária de quem assinou).
if ! gpg --homedir "$CONFERIR" --batch --status-file "$CONFERIR/estado" --verify SHA256SUMS.asc SHA256SUMS; then
  falhar "a assinatura das somas não confere com a chave pública do repositório (a saída do gpg está acima)"
fi
validas="$(grep '^\[GNUPG:\] VALIDSIG ' "$CONFERIR/estado" || true)"
[ "$(grep -c . <<< "$validas" || true)" = 1 ] || falhar "o SHA256SUMS.asc não tem exatamente uma assinatura válida"
de_quem="$(awk '{ print $NF }' <<< "$validas")"
[ "$de_quem" = "$IMPRESSAO" ] || falhar "a assinatura é da chave $de_quem, e não da pinada ($IMPRESSAO)"
sha256sum --check --quiet SHA256SUMS
echo "SHA256SUMS e SHA256SUMS.asc conferidos contra a chave $IMPRESSAO (${#ARQUIVOS[@]} arquivo(s))"
