#!/usr/bin/env bash
# Builds dist/ with the zip of every addon and the release.json read by WowUp.
# Usage: scripts/package.sh v3.1.0
set -euo pipefail

version="${1:?Missing version, for example v3.1.0}"
cd "$(dirname "$0")/.."
zip_name="juan-wow-addons-${version}-forever.zip"

rm -rf dist
mkdir -p dist/tmp

# An addon is any folder containing a .toc with the same name.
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
