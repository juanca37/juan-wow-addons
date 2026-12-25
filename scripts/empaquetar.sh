#!/usr/bin/env bash
# Crea en dist/ el zip con todos los addons y el release.json que lee WowUp.
# Uso: scripts/empaquetar.sh v3.1.0
set -euo pipefail

version="${1:?Falta la versión, por ejemplo v3.1.0}"
cd "$(dirname "$0")/.."
zip_name="juan-wow-addons-${version}-forever.zip"

rm -rf dist
mkdir -p dist/tmp

# Un addon es cualquier carpeta que tenga dentro un .toc con su mismo nombre.
for toc in */*.toc; do
  addon="$(dirname "$toc")"
  [ "$addon" = "$(basename "$toc" .toc)" ] || continue
  cp -r "$addon" dist/tmp/
  sed -i "s/@version@/${version#v}/" "dist/tmp/$addon/$addon.toc"
done

(cd dist/tmp && zip -qr "../$zip_name" .)
rm -rf dist/tmp

cat > dist/release.json <<JSON
{"releases":[{"filename":"$zip_name","nolib":false,"metadata":[{"flavor":"forever","interface":16001}]}]}
JSON
