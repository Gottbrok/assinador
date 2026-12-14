#!/usr/bin/env bash
# O repositório APT do Assinador (F7d do plano), SEM assinatura: quem assina é o `assinar-indices.sh`.
#
#   instaladores/linux/repositorio/montar-apt.sh <pasta com os .deb> <pasta do site>
#
# Escreve `<site>/apt/pool/main/c/confidata-assinador/` com cada `.deb` pelo nome canônico
# (`confidata-assinador_<versão>_<arquitetura>.deb`), os índices `Packages` e `Packages.gz` de `amd64` e
# `arm64` em `dists/stable/main/binary-<arq>/`, e o `dists/stable/Release` com as somas SHA-256. O
# repositório se remonta inteiro a cada publicação (decisão 2 da F7d): a pasta `apt` é apagada antes.
# Só entra pacote `confidata-assinador` de produção (sem `~dev` na versão).
set -euo pipefail

if [ "$#" -ne 2 ]; then
  echo "uso: $0 <pasta com os .deb> <pasta do site>" >&2
  exit 2
fi
ENTRADA="$(cd "$1" && pwd)"
SITE="$(mkdir -p "$2" && cd "$2" && pwd)"
APT="$SITE/apt"
POOL="pool/main/c/confidata-assinador"
ARQUITETURAS=(amd64 arm64)

rm -rf "$APT"
mkdir -p "$APT/$POOL"
achou=0
for deb in "$ENTRADA"/*.deb; do
  [ -e "$deb" ] || continue
  nome="$(dpkg-deb -f "$deb" Package)"
  versao="$(dpkg-deb -f "$deb" Version)"
  arquitetura="$(dpkg-deb -f "$deb" Architecture)"
  [ "$nome" = confidata-assinador ] || { echo "$(basename "$deb") não é o confidata-assinador ($nome)" >&2; exit 1; }
  case "$versao" in *~*|*-*) echo "$(basename "$deb") é de desenvolvimento ($versao)" >&2; exit 1 ;; esac
  case " ${ARQUITETURAS[*]} " in *" $arquitetura "*) ;; *) echo "$(basename "$deb"): arquitetura $arquitetura fora do repositório" >&2; exit 1 ;; esac
  destino="$APT/$POOL/confidata-assinador_${versao}_${arquitetura}.deb"
  [ ! -e "$destino" ] || { echo "dois pacotes para $versao $arquitetura" >&2; exit 1; }
  cp "$deb" "$destino"
  achou=$((achou + 1))
done
[ "$achou" -gt 0 ] || { echo "nenhum .deb em $ENTRADA" >&2; exit 1; }

cd "$APT"
for arquitetura in "${ARQUITETURAS[@]}"; do
  indice="dists/stable/main/binary-$arquitetura"
  mkdir -p "$indice"
  apt-ftparchive -o APT::FTPArchive::DoByHash=true --arch "$arquitetura" packages pool > "$indice/Packages"
  gzip -9n < "$indice/Packages" > "$indice/Packages.gz"
done
# O Release se escreve fora da pasta que ele descreve e entra depois (o apt-ftparchive lista os arquivos
# que encontra). Com `DoByHash`, cada índice ganha a cópia imutável em `by-hash/SHA256/<soma>` e o
# Release diz `Acquire-By-Hash: yes`: o apt pede o índice pela soma que o InRelease assinou, e o cache do
# Pages (10 minutos) não serve mais um Packages de outra publicação ("Hash Sum mismatch"). O
# `herdar-do-site-no-ar.sh` mantém no ar as cópias que os InRelease ainda em cache citam.
release="$(mktemp)"
apt-ftparchive \
  -o APT::FTPArchive::DoByHash=true \
  -o APT::FTPArchive::Release::Origin="Assinador uShield" \
  -o APT::FTPArchive::Release::Label="Assinador uShield" \
  -o APT::FTPArchive::Release::Suite=stable \
  -o APT::FTPArchive::Release::Codename=stable \
  -o APT::FTPArchive::Release::Architectures="${ARQUITETURAS[*]}" \
  -o APT::FTPArchive::Release::Components=main \
  -o APT::FTPArchive::Release::Description="Assinador uShield: certificado digital A3 no navegador" \
  -o APT::FTPArchive::MD5=false -o APT::FTPArchive::SHA1=false -o APT::FTPArchive::SHA512=false \
  release dists/stable > "$release"
mv "$release" dists/stable/Release
chmod 644 dists/stable/Release
echo "repositório APT em $APT: $achou pacote(s)"
