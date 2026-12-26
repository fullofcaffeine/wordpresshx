#!/usr/bin/env bash
set -euo pipefail

# Build the Haxe part, put it in the plugin's folder, and write corner-shop.zip.
cd "$(dirname "${BASH_SOURCE[0]}")"
(cd haxe && npm run build)
rm -rf corner-shop/offers corner-shop.zip
cp -R haxe/build/wordpress/corner-shop corner-shop/offers
zip --quiet --recurse-paths corner-shop.zip corner-shop --exclude '*/.gitignore'
