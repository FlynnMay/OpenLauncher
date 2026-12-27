#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

mode=${1:-release}
out=build/editor
dest=apps/tv/assets/editor

(cd apps/editor && flutter build web "--$mode" -o "../../$out" \
  --base-href / --no-web-resources-cdn --no-wasm-dry-run)

find "$dest" -type f ! -name .gitkeep -delete

files=(
  index.html favicon.png flutter_bootstrap.js main.dart.js
  canvaskit/canvaskit.js canvaskit/canvaskit.wasm
  canvaskit/chromium/canvaskit.js canvaskit/chromium/canvaskit.wasm
  assets/AssetManifest.bin assets/AssetManifest.bin.json
  assets/FontManifest.json
)
while IFS= read -r file; do files+=("$file"); done \
  < <(cd "$out" && find assets/fonts assets/shaders -type f | sort)

for file in "${files[@]}"; do
  gzip -9nc "$out/$file" > "$dest/${file//\//__}"
done

find "$dest" -type f ! -name version ! -name .gitkeep | sort | xargs cat \
  | sha256sum | cut -c1-16 > "$dest/version"

echo "Editor: ${#files[@]} files, $(du -sh "$dest" | cut -f1) in $dest"
