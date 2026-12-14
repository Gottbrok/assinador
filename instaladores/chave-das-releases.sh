# shellcheck shell=bash
# A guarda da chave das releases, compartilhada por quem assina com ela (F7a e F7d do plano): as somas
# (`somas-e-assinatura.sh`), os índices do repositório APT e DNF e o `.rpm`
# (`linux/repositorio/assinar-indices.sh` e `assinar-rpm.sh`). Arquivo para `source`, nunca para rodar:
# quem o carrega define `RAIZ` (a raiz do repositório) antes.
#
# Confere a regra 13 do CLAUDE.md antes de qualquer assinatura: a pública do repositório é UMA chave
# primária, é a da impressão pinada, e não traz parte privada; o segredo traz a primária só como ESBOÇO
# e exatamente uma subchave de assinatura, cifrada com a senha. Deixa prontos dois chaveiros
# descartáveis, `$ASSINAR` (só o segredo) e `$CONFERIR` (só a pública), apagados na saída, e
# `$IMPRESSAO`. O segredo nunca aparece na saída.

PUBLICA="$RAIZ/protocolo/chave-gpg-das-releases.asc"
PINADA="$RAIZ/protocolo/chave-gpg-das-releases.impressao"

falhar() {
  echo "$1" >&2
  exit 1
}

[ -s "$PUBLICA" ] || falhar "falta a chave pública das releases em protocolo/chave-gpg-das-releases.asc (ela entra na F7a)"
[ -s "$PINADA" ] || falhar "falta a impressão digital da chave das releases em protocolo/chave-gpg-das-releases.impressao"
IMPRESSAO="$(cat "$PINADA")"
if ! [[ "$IMPRESSAO" =~ ^[0-9A-F]{40}$ || "$IMPRESSAO" =~ ^[0-9A-F]{64}$ ]]; then
  falhar "protocolo/chave-gpg-das-releases.impressao tem de ser uma linha só com a impressão digital, em hexadecimal maiúsculo, como o gpg a imprime"
fi
if grep -q 'PRIVATE KEY BLOCK' "$PUBLICA"; then
  falhar "protocolo/chave-gpg-das-releases.asc tem chave PRIVADA: tire-a do repositório e revogue a subchave"
fi
[ -n "${ASSINADOR_GPG_CHAVE:-}" ] || falhar "falta a subchave das releases em ASSINADOR_GPG_CHAVE (o segredo do ambiente release)"
[ -n "${ASSINADOR_GPG_SENHA:-}" ] || falhar "falta a senha da subchave em ASSINADOR_GPG_SENHA (o segredo do ambiente release): a subchave só vive no segredo cifrada"

# Dois chaveiros descartáveis: um só com o segredo (quem assina) e um só com a pública do
# repositório (quem confere).
ASSINAR="$(mktemp -d)"
CONFERIR="$(mktemp -d)"
limpar() {
  gpgconf --homedir "$ASSINAR" --kill gpg-agent 2>/dev/null || true
  gpgconf --homedir "$CONFERIR" --kill gpg-agent 2>/dev/null || true
  rm -rf "$ASSINAR" "$CONFERIR"
}
trap limpar EXIT
chmod 700 "$ASSINAR" "$CONFERIR"

# A impressão digital da chave primária que vem logo depois da linha `pub` ou `sec` da listagem.
impressao_da_primaria() {
  awk -F: -v tipo="$1" '$1 == tipo { achou = 1; next } achou && $1 == "fpr" { print $10; exit }'
}

# A pública: uma chave primária só, a pinada, sem parte privada.
listagem="$(gpg --homedir "$CONFERIR" --batch --with-colons --show-keys "$PUBLICA")"
primarias="$(grep -c '^pub:' <<< "$listagem" || true)"
[ "$primarias" = 1 ] || falhar "protocolo/chave-gpg-das-releases.asc tem $primarias chaves primárias, e tem de ter uma só"
if grep -q '^sec:' <<< "$listagem"; then
  falhar "protocolo/chave-gpg-das-releases.asc tem chave PRIVADA: tire-a do repositório e revogue a subchave"
fi
da_publica="$(impressao_da_primaria pub <<< "$listagem")"
[ "$da_publica" = "$IMPRESSAO" ] || falhar "a chave pública do repositório ($da_publica) não é a da impressão pinada ($IMPRESSAO)"
gpg --homedir "$CONFERIR" --batch --quiet --import "$PUBLICA"

# O segredo: a mesma chave, com a primária só como esboço (`#` no campo 15) e uma subchave de
# assinatura (`s` nas capacidades), presente e nem vencida nem revogada.
printf '%s' "$ASSINADOR_GPG_CHAVE" | gpg --homedir "$ASSINAR" --batch --quiet --import
segredo="$(gpg --homedir "$ASSINAR" --batch --with-colons --list-secret-keys)"
[ "$(grep -c '^sec:' <<< "$segredo" || true)" = 1 ] || falhar "ASSINADOR_GPG_CHAVE tem de trazer uma chave só"
do_segredo="$(impressao_da_primaria sec <<< "$segredo")"
[ "$do_segredo" = "$IMPRESSAO" ] || falhar "a chave de ASSINADOR_GPG_CHAVE ($do_segredo) não é a da impressão pinada ($IMPRESSAO)"
if [ "$(awk -F: '$1 == "sec" { print $15 }' <<< "$segredo")" != "#" ]; then
  falhar "ASSINADOR_GPG_CHAVE traz a chave PRIMÁRIA inteira: ela fica fora do CI, e o segredo leva só a subchave de assinatura (gpg --export-secret-subkeys)"
fi
subchaves="$(awk -F: '$1 == "ssb" && $12 ~ /s/ && $15 != "#" && $2 != "e" && $2 != "r" { n++ } END { print n + 0 }' <<< "$segredo")"
[ "$subchaves" = 1 ] || falhar "ASSINADOR_GPG_CHAVE traz $subchaves subchaves de assinatura utilizáveis, e tem de trazer uma"
