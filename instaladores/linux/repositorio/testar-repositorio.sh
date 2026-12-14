#!/usr/bin/env bash
# Instala o Assinador PELO REPOSITÓRIO, em contêineres, como a pessoa instala (F7d do plano).
#
#   instaladores/linux/repositorio/testar-repositorio.sh <pasta do site> <versão esperada> [<.deb anterior>]
#
# Serve o site montado e assinado por HTTP local e, sem nunca desligar a conferência de assinatura
# (nada de `trusted=yes` nem `gpgcheck=0`):
#   - Ubuntu 24.04 e Debian 12: os três passos da tela (a chave, o `.sources`, o `apt install`), com o
#     endereço trocado pelo local; confere a versão, que o `.sources` do pacote é o servido (o dpkg não
#     pergunta qual manter) e que a nota do `_apt` ("sem isolamento") não aparece. Com o `.deb`
#     anterior, instala-o primeiro pelo arquivo e prova que o `apt` sobe para a versão esperada.
#   - Fedora 43 e Rocky 9 (glibc 2.34, o piso do pacote): o `.repo` com o endereço local e o
#     `dnf install`, com a chave importada do repositório. O Rocky 9 é o rpm mais antigo que o pacote
#     alcança: é ele que prova a assinatura EdDSA do `.rpm` (decisão da auditoria da F7d).
# Sem repositório DNF no site (nenhum `.rpm` assinado), as distribuições rpm são puladas, com aviso.
set -euo pipefail

if [ "$#" -lt 2 ] || [ "$#" -gt 3 ]; then
  echo "uso: $0 <pasta do site> <versão esperada> [<.deb anterior>]" >&2
  exit 2
fi
SITE="$(cd "$1" && pwd)"
ESPERADA="$2"
ANTERIOR="${3:-}"
PORTA="${PORTA_DO_REPOSITORIO:-18571}"
LOCAL="http://127.0.0.1:$PORTA"

python3 -m http.server "$PORTA" --bind 127.0.0.1 --directory "$SITE" >/dev/null 2>&1 &
SERVIDOR=$!
EXTRA="$(mktemp -d)"
trap 'kill "$SERVIDOR" 2>/dev/null || true; rm -rf "$EXTRA"' EXIT
chmod 755 "$EXTRA"
for _ in $(seq 1 50); do
  curl -fsS "$LOCAL/chave.asc" >/dev/null 2>&1 && break
  sleep 0.1
done
curl -fsS "$LOCAL/chave.asc" >/dev/null || { echo "o servidor local não subiu na porta $PORTA" >&2; exit 1; }
# O identificador da chave servida (os 8 últimos dígitos da impressão da primária), para o rpm conferir.
CHAVEIRO="$(mktemp -d)"
ID_DA_CHAVE="$(gpg --homedir "$CHAVEIRO" --batch --with-colons --show-keys "$SITE/chave.asc" 2>/dev/null | awk -F: '$1 == "fpr" { print substr($10, length($10) - 7); exit }')"
rm -rf "$CHAVEIRO"
[ -n "$ID_DA_CHAVE" ] || { echo "a chave.asc do site não se lê" >&2; exit 1; }
if [ -n "$ANTERIOR" ]; then
  cp "$ANTERIOR" "$EXTRA/anterior.deb"
  chmod 644 "$EXTRA/anterior.deb"
fi

read -r -d '' APT <<'FIM' || true
set -euo pipefail
local="$1" esperada="$2"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq >/dev/null
apt-get install -y -qq curl ca-certificates >/dev/null
# Os sources da imagem ficam de lado: só o nosso repositório conta.
partes=/tmp/partes
mkdir -p "$partes"
curl -fsSL "$local/assinador-ushield.gpg" -o /usr/share/keyrings/assinador-ushield.gpg
curl -fsSL "$local/assinador-ushield.sources" | sed "s#https://pacotes.ushield.app#$local#" > "$partes/teste.sources"
opcoes=(-o Dir::Etc::SourceList=/dev/null -o "Dir::Etc::SourceParts=$partes")
if [ -f /x/anterior.deb ]; then
  apt-get install -y -qq "${opcoes[@]}" /x/anterior.deb >/dev/null 2>&1 || dpkg -i /x/anterior.deb >/dev/null
  echo "anterior instalada: $(dpkg-query -W -f='${Version}' confidata-assinador)"
fi
apt-get "${opcoes[@]}" update -qq
saida="$(apt-get install -y "${opcoes[@]}" confidata-assinador 2>&1)"
if grep -qiE 'sem isolamento|unsandboxed|_apt' <<< "$saida"; then
  echo "a instalação pelo repositório mostrou a nota do _apt:" >&2
  echo "$saida" >&2
  exit 1
fi
versao="$(dpkg-query -W -f='${Version}' confidata-assinador)"
[ "$versao" = "$esperada" ] || { echo "instalou $versao, e a esperada é $esperada" >&2; exit 1; }
curl -fsSL "$local/assinador-ushield.sources" | cmp -s - /etc/apt/sources.list.d/assinador-ushield.sources \
  || { echo "o .sources do pacote não é o servido pelo repositório" >&2; exit 1; }
cmp -s /usr/share/keyrings/assinador-ushield.gpg <(curl -fsSL "$local/assinador-ushield.gpg") \
  || { echo "a chave do pacote não é a servida pelo repositório" >&2; exit 1; }
/usr/lib/confidata-assinador/assinador versao
echo "ok"
FIM

read -r -d '' DNF <<'FIM' || true
set -euo pipefail
local="$1" esperada="$2" id_da_chave="$3"
mkdir -p /tmp/repos
curl -fsSL "$local/assinador-ushield.repo" | sed "s#https://pacotes.ushield.app#$local#" > /tmp/repos/assinador-ushield.repo
dnf -y -q --setopt=reposdir=/tmp/repos install confidata-assinador
versao="$(rpm -q --qf '%{VERSION}' confidata-assinador)"
[ "$versao" = "$esperada" ] || { echo "instalou $versao, e a esperada é $esperada" >&2; exit 1; }
# A chave importada é a do repositório: o gpg-pubkey se nomeia pelo identificador da primária (os 8
# últimos dígitos da impressão; no rpm 6, a impressão inteira, que os contém).
rpm -q gpg-pubkey --qf '%{VERSION}\n' | grep -qi "$id_da_chave" || { echo "a chave $id_da_chave do repositório não foi importada" >&2; exit 1; }
# sha256sum, e não cmp: as imagens mínimas do Fedora e do Rocky não trazem o diffutils.
[ "$(curl -fsSL "$local/assinador-ushield.repo" | sha256sum)" = "$(sha256sum < /etc/yum.repos.d/assinador-ushield.repo)" ] \
  || { echo "o .repo do pacote não é o servido pelo repositório" >&2; exit 1; }
/usr/lib/confidata-assinador/assinador versao
echo "ok"
FIM

for imagem in ubuntu:24.04 debian:12; do
  echo "== $imagem pelo repositório APT"
  docker run --rm --network host -v "$EXTRA:/x:ro" "$imagem" bash -c "$APT" _ "$LOCAL" "$ESPERADA"
done
if [ -s "$SITE/dnf/x86_64/repodata/repomd.xml" ]; then
  for imagem in fedora:43 rockylinux:9; do
    echo "== $imagem pelo repositório DNF"
    docker run --rm --network host "$imagem" bash -c "$DNF" _ "$LOCAL" "$ESPERADA" "$ID_DA_CHAVE"
  done
else
  echo "aviso: sem repositório DNF no site; Fedora e Rocky pulados"
fi
echo "repositório conferido: $ESPERADA"
