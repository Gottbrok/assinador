#!/usr/bin/env bash
# Assina o `.rpm` por dentro com a subchave das releases (F7d do plano; decisão 4: o `.repo` pede
# `gpgcheck=1`). Roda no job `publicar` do release.yml ANTES do `somas-e-assinatura.sh`, então o
# arquivo da release, as somas e o repositório falam do mesmo `.rpm`, o assinado.
#
#   ASSINADOR_GPG_CHAVE=<subchave, armada> ASSINADOR_GPG_SENHA=<senha> \
#     instaladores/linux/repositorio/assinar-rpm.sh <arquivo.rpm>...
#
# Passa pela guarda das somas e confere cada pacote depois, como quem instala confere: `rpm -K` num
# banco descartável que conhece SÓ a chave pública do repositório. A senha vai por arquivo dentro do
# chaveiro descartável (700), apagado na saída com ele.
set -euo pipefail

if [ "$#" -lt 1 ]; then
  echo "uso: $0 <arquivo.rpm>..." >&2
  exit 2
fi
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
# shellcheck source=../../chave-das-releases.sh
source "$RAIZ/instaladores/chave-das-releases.sh"
command -v rpmsign >/dev/null || falhar "falta o rpmsign (no Ubuntu, sudo apt-get install rpm)"

# O umask só para o arquivo da senha: o rpmsign reescreve o pacote, e com 077 o .rpm sairia 0600.
(umask 077 && printf '%s' "$ASSINADOR_GPG_SENHA" > "$ASSINAR/senha")
BANCO="$(mktemp -d)"
rpm --dbpath "$BANCO" --import "$PUBLICA"
for pacote in "$@"; do
  # O `%__gpg` do rpm do Ubuntu aponta um caminho que não existe ("Could not exec gpg"): vai o do PATH.
  rpmsign --addsign \
    --define "__gpg $(command -v gpg)" \
    --define "_gpg_path $ASSINAR" \
    --define "_gpg_name $IMPRESSAO" \
    --define "_gpg_sign_cmd_extra_args --batch --pinentry-mode loopback --passphrase-file $ASSINAR/senha --digest-algo SHA512" \
    "$pacote" >/dev/null
  resultado="$(rpm --dbpath "$BANCO" -K "$pacote")"
  echo "$resultado"
  grep -q 'signatures OK' <<< "$resultado" || { rm -rf "$BANCO"; falhar "a assinatura de $(basename "$pacote") não confere com a chave pública do repositório"; }
done
rm -rf "$BANCO"
